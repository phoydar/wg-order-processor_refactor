# PRD 00 — Master / Platform Overview

**Product:** WG Order Processor
**Owner:** Wallace Graphics — Operations Engineering
**Status:** Greenfield build proposal
**Date:** 2026-05-05

---

## 1. Problem statement

Wallace Graphics fulfills high-volume B2B government-document print orders. Orders arrive as bulk CSV uploads from upstream systems, must be validated against a SKU catalog, routed through two production ERPs (PACE for back-office, SiteFlow for the press floor), shipped via multiple carriers (UPS, FedEx, USPS), and finally invoiced back to the originating system via "postback" files. Today this work is split across spreadsheets, manual ERP entry, and ad-hoc scripts. We need a single system of record that:

- Ingests bulk orders reliably with verifiable validation.
- Drives PACE and SiteFlow programmatically with retry-safe contracts.
- Tracks every shipment, label, and tracking number to the line-item level.
- Posts back invoiceable line items to the upstream system on a daily cadence.
- Provides operations staff with a web UI for monitoring, manual intervention, returns, and admin tasks.

## 2. Users & personas

| Persona | Primary use |
|---|---|
| **Ops Coordinator** | Uploads order CSVs, monitors job progress, intervenes on validation failures, marks orders shipped, files returns. |
| **Production Operator** | Reads job status / assets via SiteFlow; rarely touches our UI directly. |
| **Finance / Billing** | Reviews postback files, retries failed invoice items. |
| **Admin** | Manages SKU catalog, customers, user accounts, integration credentials. |
| **Upstream system (machine)** | Sends order CSVs and consumes postback files. |
| **Downstream ERPs (machine)** | PACE (orders/parts/shipments), SiteFlow (production workflow), Zapier (signaling). |

## 3. Goals

1. **Single source of truth** for an order's lifecycle: ingested → validated → produced → shipped → invoiced.
2. **Idempotent integrations** with PACE and SiteFlow — replays don't double-create.
3. **Audit trail** for every state mutation (who/what/when).
4. **Operator UI** with sub-second list views and clear failure surfaces.
5. **Recoverability** — every async step has a queue, retry policy, and replay endpoint.
6. **Compliance** with government-document handling expectations (no PII in logs; signed S3 URLs only; role-based access).

## 4. Non-goals (V1)

- Replacing PACE or SiteFlow themselves.
- Customer-facing order placement (we do not take orders directly).
- Real-time press scheduling — that remains in SiteFlow.
- Marketing/analytics dashboards beyond ops counts.

## 5. High-level architecture

- **Backend:** NestJS (TypeScript) modular monolith with DDD layering (`domain/`, `application/`, `infrastructure/`).
- **Frontend:** React SPA (Vite) admin app — internal users only, behind SSO/JWT.
- **Persistence:** PostgreSQL via TypeORM. Migrations checked in.
- **Async:** Redis-backed Bull queues for every external integration and heavy I/O.
- **Object storage:** AWS S3 — two buckets (internal archive + client-shared) with strict prefix conventions.
- **Observability:** structured JSON logs, ActivityLog table for business-event audit, queue dashboard at `/admin/queues`.
- **Deploy:** Single backend service + worker process + frontend. Infrastructure-as-code at the env level.

## 6. Cross-cutting requirements

### 6.1 Authentication & authorization
- JWT bearer tokens for API users.
- Role model: `admin`, `ops`, `viewer`. RBAC enforced at controller layer; row-level filters for views that should respect tenant/role.
- Webhook endpoints use shared-secret signatures; never accept unauthenticated webhooks.
- Service-to-service callers (PACE proxy, integration scripts) authenticate with scoped API keys, rotated quarterly.

### 6.2 Audit & activity logging
- Every business-event mutation writes an `ActivityLog` row with `entity_type`, `entity_id`, `action`, `actor`, `metadata`, `occurred_at`.
- All external API calls (PACE, SiteFlow, Zapier, carriers) log a request/response trace with redacted credentials.
- Audit retention: 2 years online, archived after.

### 6.3 Integration patterns
- **One outbound webhook service** (`ZapierWebhookService`) with explicit retry policy enum (`FIRE_AND_FORGET` | `RETRY_3X`).
- **Typed status events** (`{entity}.status.{newStatus}`) emitted from a single owner per entity; all listeners typed.
- **All CSV ingestion** flows through one parser (`CsvProcessorService`) and one validator (`CsvValidationService`) — no direct `csv-parse` imports outside `shared/`.
- **All bulk SQL updates** flow through `BulkUpdateHelper` (CASE WHEN or VALUES variants).
- **All queue processors** subclass a common base providing structured logging + retry telemetry.

### 6.4 Idempotency
- External-write operations (PACE create, SiteFlow submit, shipment create) check for existing remote state before creating. A second invocation with the same business key must be a no-op + audit row.

### 6.5 Configuration & secrets
- All third-party URLs, bucket names, and webhook targets resolved by logical name from env. **No hardcoded URLs in source.**
- Secrets via environment + cloud secret manager; never in `.env` checked-in samples.

### 6.6 Observability
- Structured JSON logs with `correlationId` per HTTP request and `jobId` per queue job.
- Health endpoints: `/healthz` (liveness), `/readyz` (DB + Redis check).
- Queue dashboard at `/admin/queues` (basic auth in non-prod; SSO in prod).

### 6.7 Performance targets
- Order CSV ingest: 10,000 lines in < 30 s p95.
- Order list view: < 500 ms p95 with full-text + filter on 1M-row dataset.
- Webhook ingest: < 200 ms ack-and-queue.
- PACE/SiteFlow outbound: < 60 s end-to-end per job at p95 (including retries).

### 6.8 Compliance
- Government-document content stored in S3 only with server-side encryption (SSE-S3 or KMS).
- No PII in logs (addresses redacted to ZIP-prefix in logs; full address only in DB).
- Role-based UI; viewer cannot mutate.

## 7. Module map (V1)

| Module | PRD |
|---|---|
| Order intake, validation, asset verification | [01](01-order-intake.md) |
| Production workflow (jobs, PACE, SiteFlow) | [02](02-production-workflow.md) |
| Shipping & fulfillment | [03](03-shipping.md) |
| Postback & invoicing | [04](04-postback-invoicing.md) |
| Returns & weekly reporting | [05](05-returns.md) |
| Platform, admin, catalog, dashboard | [06](06-platform-admin.md) |

## 8. Success metrics (90 days post-launch)

| Metric | Target |
|---|---|
| Orders processed / day | ≥ current volume + 25% headroom |
| Order ingest validation failure rate | < 2% |
| PACE/SiteFlow integration error rate | < 0.5% per call |
| Postback files delivered on time (daily SLA) | ≥ 99% |
| Manual operator interventions / 1k orders | < 5 |
| MTTR for failed-job replay | < 10 min |

## 9. Open questions

- Scale of historical migration: do we backfill PACE/SiteFlow IDs into the new system, or start clean from a cutover date?
- Multi-tenant or single-tenant V1? (Assumed single-tenant — Wallace Graphics only.)
- Cloud platform decision drives queue/observability tooling choice.

## 10. Risks

| Risk | Mitigation |
|---|---|
| PACE / SiteFlow API instability | Every call retried via queue; circuit-break adapter; structured failure log. |
| CSV format drift from upstream | Strict schema with versioned validation; breakage surfaced in UI before persistence. |
| Carrier API outages | Tracking ingest is async/CSV-driven, not real-time; webhook stale-tolerance ≥ 24h. |
| Duplicate work from event replays | Idempotency keys on every external-write operation. |
