# PRD 02 — Production Workflow Orchestration (Jobs, PACE, SiteFlow)

**Parent:** [00-master.md](00-master.md)
**Modules:** `jobs`, `pace`, `siteflow`

## 1. Problem

A persisted job needs to flow into two production systems:
- **PACE ERP** for back-office accounting / parts / shipment records.
- **SiteFlow** for the press-floor production workflow (imposition, batching, printing).

Both systems must be driven programmatically with retry-safe contracts. Their lifecycles converge: SiteFlow drives "print-ready" / "shipped" notifications; PACE owns the financial record. We need one orchestrator that owns the job's status across both, with a single status taxonomy and a clean event surface for the rest of the system.

## 2. Users & primary workflows

- **Ops Coordinator** sees a job appear after CSV ingest, watches it transition through statuses, intervenes only on failures.
- **Production Operator** scans batches in SiteFlow; status updates flow back into our system.
- **Finance** sees PACE ID populated on each job for downstream reconciliation.

## 3. Goals

1. Single status state machine for a `Job`.
2. Single orchestrator for the PACE create-job sequence (create initial, parts, status, production status).
3. Reliable inbound webhook ingest from SiteFlow.
4. Print-ready polling driving batch creation in SiteFlow.
5. Idempotent re-runs — retrying a step never double-creates remote records.

## 4. Non-goals

- Replacing PACE or SiteFlow.
- Real-time press scheduling.
- Bidirectional sync of arbitrary PACE fields — we only push our owned fields and read job/part identifiers back.

## 5. Job state machine

```
Ingested → JobCreated → SubmittingToSiteflow → SubmittedToSiteflow
        → Printing → PrintReady → BatchCreated → Producing
        → Shipping → Shipped → Complete
                  → Errored (terminal until recovery action)
```

Every transition writes an `ActivityLog` row and emits a typed `JobStatusChangedEvent`.

## 6. Functional requirements

### 6.1 Endpoints (jobs)

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/jobs` | Paginated list with filters (status, jobNumber, dateRange). |
| `GET` | `/jobs/:jobNumber` | Job + summary + per-version totals. |
| `PATCH` | `/jobs/:jobNumber/status` | Manual status override (admin only). |
| `POST` | `/jobs/:jobNumber/versions/:version/mark-shipped` | Bulk mark a version as shipped (operator action). |
| `PATCH` | `/jobs/sequence/current` | Admin: reset job sequence (audit-logged). |

### 6.2 PACE integration (single orchestrator)

One `PaceJobOrchestratorService` walks:
1. `createInitialJob` (handpack as part 01).
2. Loop `createJobPart` for remaining parts; `createJobPartComponents` for multi-part SKUs.
3. `updateJobStatus` → `O` (Open).
4. Loop `updateJobPartProductionStatus` with retry/backoff (2s/4s/6s).

Trigger sources (one only — chosen at orchestrator entry, not duplicated):
- Direct: `POST /pace/job/:jobNumber` (admin).
- Event: `job.parts.saved` (default production trigger).

Idempotency: query PACE for existing job before `createInitialJob`; short-circuit if found and audit-log the dedupe.

### 6.3 PACE adapter

- One adapter (`PaceOrderAdapter`) with `makeAuthenticatedRequest` providing token caching (1h), connection-error retry, and structured error logging.
- Methods: `createInitialJob`, `createJobPart`, `createJobPartComponents`, `updateJobStatus`, `updateJobPartProductionStatus`, `readJobPart`, `createJobShipment`, `createJobShipments`.
- Generic proxy endpoint `ALL /pace/proxy/*path` for legacy callers; protected by separate API-key guard; logs every call.

### 6.4 SiteFlow outbound

`CreateSiteflowOrderUseCase` orchestrates per-job:
1. `sortOrdersBySla` (Daily / Large / Update grouping).
2. `sortOrdersByShipVia` (carrier sort within group).
3. `assignWallNumbers` (DB write to SalesOrder).
4. `createAndValidateOrders` (persist `SiteflowOrder` aggregates: PENDING_VALIDATION → VALIDATED).
5. `submitOrders` with retry; on success emit `siteflow.orders.submitted`.

### 6.5 SiteFlow inbound webhooks

- One controller exposing endpoints per event type (`order.status.*`, `shipment.*`, `component.printed`, `stock.alert`, `sub-batch.*`).
- All endpoints validate signature, ack-and-queue (Bull `siteflow-webhooks`, 3 retries with exponential backoff), return `200` in < 200ms.
- A single `WebhookProcessor` routes by event type to:
  - Order status events → `HandleSiteflowWebhookUseCase` updates `SiteflowOrder.status`, emits typed `OrderStatusChangedEvent`.
  - `shipment.shipped` → shipping module (PRD 03) `HandleShipmentShippedWebhookUseCase`.
  - Sub-batch events → captured raw initially; specific handlers added as product defines them.
- Every event captured to `SiteflowWebhookEvent` regardless of further handling.

### 6.6 Print-ready polling

- `PrintReadyPollingService` listens to `siteflow.orders.submitted` and polls every 2 minutes for that job's orders.
- When all orders for a job report `PRINT_READY`:
  1. Fetch open buckets from SiteFlow.
  2. Sort buckets via `BucketSortingService` (persists `SiteflowBucket`).
  3. Loop `createBatchFromBucket` against SiteFlow.
  4. Notify Zapier (`printReady` webhook, fire-and-forget).
- Polling has a hard cap (e.g., 24h) and emits `job.printReadyTimeout` on expiry.

## 7. Domain model (entities)

| Entity | Notes |
|---|---|
| `JobPart` | partNumber (PACE-assigned), press, template, quantity, isProcessed. |
| `JobItem` | per-job summary aggregation. |
| `JobShippingSummary` | aggregated ship-via counts per job. |
| `SiteflowOrder` | siteflowOrderId, status, errorMessage, submissionResponse JSONB. |
| `SiteflowBucket` | bucket id, sort key, batch metadata. |
| `SiteflowWebhookEvent` | raw capture of every event. |
| `ApiIntegrationLog` | request/response pairs to PACE / SiteFlow. |

## 8. Cross-feature contracts

- Listens: `order.file.processed` (PRD 01).
- Emits: `JobStatusChangedEvent`, `OrderStatusChangedEvent`, `siteflow.orders.submitted`, `siteflow.orders.created`.
- Calls: shipping (`HandleShipmentShippedWebhookUseCase`), postback (on `Complete`), Zapier via shared service.

## 9. Non-functional requirements

- Webhook ack ≤ 200ms.
- PACE outbound retry budget: 3 attempts with backoff; total budget < 30s before deferring to manual review.
- Polling cadence configurable per environment.
- All adapter calls log to `ApiIntegrationLog`.

## 10. Acceptance criteria

- Replaying the same `job.parts.saved` event twice creates PACE job exactly once.
- A SiteFlow webhook for an unknown order is captured but does not error.
- Manual status override is possible only with `admin` role and writes a clearly attributed activity log.
- Loss of Redis (queue down) does not lose webhooks: SiteFlow retries via signed-acks and our endpoint returns 5xx until queue is healthy.

## 11. Open questions

- Whether the print-ready poll should be replaced by an explicit SiteFlow webhook event (eliminate polling).
- Whether `createJobPartComponents` is needed for all SKUs or only multi-part — confirm with PACE owner.
