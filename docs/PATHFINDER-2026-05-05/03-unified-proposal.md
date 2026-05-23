# Unified Architecture Proposal — Phase 3

Synthesis of consolidations to apply, derived from `02-duplication-report.md`. Each proposal: simplest viable design, single entry point, named call-site rewrites, and explicit acceptance of any capability loss.

Findings #10 (postback fallback) and #11 (siteflow stubs) are legitimate specialization and excluded from unification.

---

## Unified system A — Single `ShipmentCreatorService` (shipping-owned)

**Problem:** Two parallel implementations actively used in production (finding #1).

**Design:**
- Canonical home: `apps/api/src/shipping/domain/services/shipment-creator.service.ts`.
- Move `mapCarrierService` and the `shipmentData.jobNumber` fallback (currently in the orders copy) into the shipping copy.
- Delete `apps/api/src/orders/domain/services/shipment-creator.service.ts`.

**Call-site rewrites:**
- `apps/api/src/orders/orders.module.ts:100` — remove provider.
- `apps/api/src/orders/application/use-cases/mark-sales-order-as-shipped.use-case.ts:92` — inject from `ShippingCoreModule`; method signature unchanged.
- `apps/api/src/jobs/jobs.module.ts:75` — import `ShippingCoreModule`, remove orders-side provider reference.
- `apps/api/src/shipping/shipping-core.module.ts:31` — already exports the canonical service; no change needed.

**Capability loss:** none. The shipping version simply gains the orders helpers.

**Anti-patterns rejected:** keeping a thin orders-side facade "for backwards compat"; introducing a `ShipmentCreatorPort` interface — there's no second implementation.

---

## Unified system B — Single PACE job orchestration

**Problem:** Two paths walk the same PACE sequence on different triggers (finding #2).

**Design:** Single use case, two thin adapters.
- New: `apps/api/src/pace/application/services/pace-job-orchestrator.service.ts` — owns the createInitialJob → parts loop → status='O' → production-status loop sequence.
- Add a `PacePartsSource` strategy with two implementations:
  - `JsonFilePacePartsSource` (current `process-pace-parts` behavior — reads `{jobNumber}_PACE_parts.json`).
  - `JobPartRepositoryPacePartsSource` (current handler behavior — reads from DB).
- Add idempotency: before `createInitialJob`, query PACE for existing job and short-circuit if present.

**Call-site rewrites:**
- `apps/api/src/pace/application/use-cases/process-pace-parts.use-case.ts:23` — becomes a 5-line wrapper that builds `JsonFilePacePartsSource` and delegates to the orchestrator.
- `apps/api/src/jobs/application/handlers/job-parts-created.handler.ts:27` — becomes a 5-line wrapper that builds `JobPartRepositoryPacePartsSource` and delegates. Or **delete entirely** if product confirms only the HTTP-trigger path is wanted.

**Capability loss:** none, assuming both triggers stay. If the handler is deleted instead, the event-driven entry point is gone — confirm with product first.

**Anti-patterns rejected:** keeping both orchestrations behind a feature flag; building a registry of orchestrators when two switch arms suffice.

---

## Unified system C — `shared.ZapierWebhookService` with explicit retry policy

**Problem:** Three retry patterns, half hardcoded URLs, several silent failures (finding #3).

**Design:**
- New: `apps/api/src/shared/services/zapier-webhook.service.ts`.
- Methods: `post(url: string, payload: unknown, policy: WebhookRetryPolicy = RETRY_3X)`.
- `WebhookRetryPolicy` is a small enum: `FIRE_AND_FORGET`, `RETRY_3X` (1s/2s/4s).
- All Zapier URLs move to env-vars; service resolves them by logical name (`postbackFile`, `printReady`, `missingPosterSkus`, `returnsReport`, `skusBulkCreated`, `paceJobOpen`).

**Call-site rewrites:**
- `postback-file.service.ts:1325` → `zapier.post('postbackFile', payload, FIRE_AND_FORGET)`.
- `print-ready-polling.service.ts:207` → `zapier.post('printReady', payload, FIRE_AND_FORGET)`.
- `missing-poster-skus-webhook.service.ts:53` → `zapier.post('missingPosterSkus', payload, FIRE_AND_FORGET)`.
- `weekly-returns-report.service.ts:231` → `zapier.post('returnsReport', payload, RETRY_3X)`. Delete local `sendToZapierWithRetry`.
- `orders/.../zapier-webhook.service.ts:79` → fold into the shared service; this file becomes a thin export.
- `pace-order.adapter.ts:289,551` → `zapier.post('paceJobOpen', payload, FIRE_AND_FORGET)` from inside `updateJobStatus`.

**Capability loss:** PACE adapter previously bundled webhook posting with its token-cached retry; we now post fire-and-forget. Acceptable: the PACE webhook is signaling-only, not a transaction.

**Anti-patterns rejected:** per-feature webhook services; introducing webhook-bus abstraction "for future providers" — Zapier is the only target.

---

## Unified system D — `BulkUpdateRequestHandler<T>` for data-imports

**Problem:** Three controller endpoints share a 6-step scaffold; validation lives in the controller (finding #4).

**Design:**
- New: `apps/api/src/data-imports/application/services/bulk-update-request-handler.ts`.
- Generic over the row DTO. Constructor parameters:
  - `csvProcessor` (already shared)
  - `validator: (row) => ValidationResult` (per-endpoint)
  - `dedupStrategy: 'per-file' | 'cross-file-keep-first' | 'cross-file-keep-last'`
  - `bulkUpdateFn: (existing, updates) => Promise<number>` (binds the repo method)
- Returns a structured per-file response identical to today.

**Call-site rewrites:**
- `data-imports.controller.ts:138 updatePosterCheckCodes` → 5-line config + handler call.
- `data-imports.controller.ts:264 updateOrderTrackingFromPostback` → same.
- `data-imports.controller.ts:432 updateOrderVersionFromCsv` → same.
- Validators live in dedicated files under `data-imports/application/validators/`, removing inline controller validation.

**Capability loss:** none.

**Anti-patterns rejected:** building a "generic data-import framework" — three endpoints don't justify a framework, just a handler.

---

## Unified system E — `shared.BulkUpdateHelper` for raw SQL

**Problem:** CASE WHEN and VALUES bulk updates re-implemented across features (finding #5).

**Design:**
- New: `apps/api/src/shared/services/bulk-update-helper.ts`.
- Two methods: `bulkUpdateByCaseWhen({ table, key, fields, rows, batchSize })` and `bulkUpdateByValues(...)`.
- Centralizes escaping, batching, EntityManager binding.

**Call-site rewrites:**
- `process-imb-tracking-csv.use-case.ts:160-175` → call `bulkUpdateByCaseWhen`.
- `transaction-columns-data-import.service.ts:143-170` → call `bulkUpdateByCaseWhen`.
- `sales-order-data-import.service.ts:151-168` → call `bulkUpdateByValues`.

**Capability loss:** none.

**Anti-patterns rejected:** ORM-style abstraction over TypeORM's existing `update()`; the helper exists specifically because the bulk paths intentionally use raw SQL for performance.

---

## Unified system F — `shared.CsvValidationService` + always-via-wrapper parsing

**Problem:** Parsing is unified but validation is fragmented; one outlier still parses directly (finding #6).

**Design:**
- New: `apps/api/src/shared/services/csv-validation.service.ts` accepting a per-domain schema (Zod or similar).
- All CSV ingestion routes through `CsvProcessorService.processFile`.
- Move data-imports controller-level row validation into per-endpoint validator files (consumed by system D).

**Call-site rewrites:**
- `process-imb-tracking-csv.use-case.ts:79` — replace direct `csv-parse` with `CsvProcessorService.processFile`.
- `data-imports.controller.ts:164-174, 308-323, 477-487, 625-670` — remove inline validation; delegate via system D.
- `orders.OrderValidationService` — keep; refactor to consume `CsvValidationService` for row-level checks.

**Capability loss:** none.

**Anti-patterns rejected:** rebuilding `OrderValidationService` from scratch — its business rules (SKU lookup, ship-method checks) are domain-specific and stay in orders.

---

## Unified system G — Status-event taxonomy

**Problem:** Inconsistent event names, missing shipment events, possibly-parallel order.status.printready handling (finding #8).

**Design:**
- New: `apps/api/src/shared/events/status-events.ts` defining `JobStatusChangedEvent`, `OrderStatusChangedEvent`, `ShipmentStatusChangedEvent` with typed payloads and a single naming convention `{entity}.status.{newStatus}`.
- Add an emit on shipment create/update inside `HandleShipmentShippedWebhookUseCase`.
- Audit `siteflow-order-status-printready.handler.ts:95` and `realtime/gateways/job-status.gateway.ts:222` — consolidate so each event has exactly one handler-of-record per concern (status persistence, websocket broadcast, Zapier post).

**Call-site rewrites:**
- `jobs/domain/services/job-status.service.ts:49` — emit typed `JobStatusChangedEvent`.
- `siteflow/.../handle-siteflow-webhook.use-case.ts:93` — emit typed `OrderStatusChangedEvent`.
- `shipping/.../handle-shipment-shipped-webhook.use-case.ts` — add typed `ShipmentStatusChangedEvent` emit (new).
- `realtime/.../job-status.gateway.ts:222,226` — listen on the new typed events.
- `siteflow/.../siteflow-order-status-printready.handler.ts:95` — Zapier post moves to a single dedicated listener (uses system C).

**Capability loss:** very small risk if the printready Zapier post is currently fired both directly and via the listener — that double-fire (if any) goes away, which is the desired correction.

**Anti-patterns rejected:** an event-bus framework; per-status concrete event classes (`JobStatusOEvent`, `JobStatusCompleteEvent` …) — the status field on a single class is enough.

---

## Unified system H — `ActivityLogService` enforcement

**Problem:** Service exists in `shared` but several critical paths skip it (finding #9).

**Design:** No new service — backfill adoption.
- Add `ActivityLogService` calls to:
  - `shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts` — log shipment created/updated.
  - `siteflow/application/use-cases/handle-siteflow-webhook.use-case.ts:54` — log order status change.
  - `data-imports/infrastructure/http/v1/data-import.controller.ts` (the bulk endpoints) — log import-job started/completed/failed (becomes part of system D's handler).

**Capability loss:** none. Cost is one extra DB write per audited operation.

**Anti-patterns rejected:** an `@LogActivity(type)` decorator — call sites are few enough that explicit calls are clearer.

---

## NOT proposed for unification

- **System #7 (Bull queue scaffold):** Low ROI. Two queues with different shapes; sharing a base class saves few lines and adds inheritance.
- **Findings #10, #11:** Legitimate.

---

## Combined target architecture (Mermaid)

```mermaid
flowchart TD
  subgraph Shared["shared/"]
    CSV["CsvProcessorService<br/>shared/services/csv-processor.service.ts"]
    CVAL["CsvValidationService (NEW)"]
    BULK["BulkUpdateHelper (NEW)"]
    ZAP["ZapierWebhookService (NEW)<br/>policy: FIRE_AND_FORGET / RETRY_3X"]
    EVT["status-events.ts (NEW)<br/>JobStatusChangedEvent / OrderStatusChangedEvent / ShipmentStatusChangedEvent"]
    ACT["ActivityLogService (existing — enforce adoption)"]
  end

  subgraph Orders
    OR_VAL["OrderValidationService<br/>(uses CVAL)"]
    OR_MARK["MarkSalesOrderAsShippedUseCase<br/>(uses shipping.ShipmentCreatorService)"]
  end

  subgraph Shipping
    SH_CREATOR["ShipmentCreatorService — canonical"]
    SH_WEBHOOK["HandleShipmentShippedWebhookUseCase<br/>emits ShipmentStatusChangedEvent"]
    SH_IMB["ProcessImbTrackingCsvUseCase<br/>(uses CSV + BULK)"]
  end

  subgraph Pace
    PC_ORCH["PaceJobOrchestratorService (NEW)<br/>+ PacePartsSource strategy"]
    PC_HTTP["ProcessPacePartsUseCase (thin)"]
    PC_HANDLER["PaceJobCreatedHandler (thin OR removed)"]
  end

  subgraph Jobs
    JB_STATUS["JobStatusService<br/>emits JobStatusChangedEvent"]
  end

  subgraph SiteFlow
    SF_HOOK["HandleSiteflowWebhookUseCase<br/>emits OrderStatusChangedEvent"]
    SF_POLL["PrintReadyPollingService<br/>(uses ZAP)"]
  end

  subgraph DataImports
    DI_HND["BulkUpdateRequestHandler<T> (NEW)"]
    DI_VALS["per-endpoint validators"]
  end

  subgraph Postback
    PB["PostbackFileService<br/>(uses ZAP, ACT)"]
  end

  subgraph Returns
    RT["WeeklyReturnsReportService<br/>(uses ZAP RETRY_3X, ACT)"]
  end

  subgraph Realtime
    RG["JobStatusGateway<br/>(consumes typed events)"]
  end

  OR_MARK --> SH_CREATOR
  SH_WEBHOOK --> SH_CREATOR
  SH_WEBHOOK --> EVT
  SH_WEBHOOK --> ACT
  SH_IMB --> CSV
  SH_IMB --> BULK

  PC_HTTP --> PC_ORCH
  PC_HANDLER -.optional.-> PC_ORCH

  JB_STATUS --> EVT
  JB_STATUS --> ACT
  SF_HOOK --> EVT
  SF_HOOK --> ACT
  SF_POLL --> ZAP

  DI_HND --> CSV
  DI_HND --> CVAL
  DI_HND --> BULK
  DI_HND --> ACT
  DI_VALS --> DI_HND

  PB --> ZAP
  RT --> ZAP

  RG --> EVT
```

---

## Sequencing recommendation

1. **A** (ShipmentCreatorService) — quick, isolated, low blast radius.
2. **C** (ZapierWebhookService) — high incident-prevention value.
3. **G** (Status-event taxonomy) — unblocks shipment audit + clean realtime listeners.
4. **B** (PACE orchestrator) — needs a product call on whether to keep the event handler.
5. **D + E + F** (data-imports + bulk SQL + CSV validation) — bundle; they touch the same files.
6. **H** (ActivityLogService backfill) — folds naturally into D and G.
