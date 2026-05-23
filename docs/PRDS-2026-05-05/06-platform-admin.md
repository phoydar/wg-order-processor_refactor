# PRD 06 — Platform, Admin, Catalog & Data Operations

**Parent:** [00-master.md](00-master.md)
**Modules:** `auth`, `skus`, `customers`, `data-imports`, `dashboard`, `realtime`, `notifications`, `shared`, `web` (UI)

## 1. Problem

The order-processing pipeline depends on a stable platform of supporting capabilities: authentication, the SKU and customer catalogs, bulk admin imports, an operator dashboard, real-time updates, outbound notifications, and a web UI to drive it all. These don't belong to a single business workflow but every workflow depends on them.

## 2. Users & primary workflows

- **Admin** manages users, SKU catalog, customer accounts, integration secrets.
- **Ops Coordinator** uses the dashboard to monitor work and the bulk import endpoints to update tracking, ship dates, poster check codes, and order versions in bulk.
- **Any user** logs in via SSO/JWT and sees role-appropriate views.

## 3. Goals

1. Single auth system (JWT) with role-based access enforced at every endpoint.
2. Authoritative SKU catalog with pricing, weight, dimensions, and active/inactive flag.
3. Self-service bulk admin imports with consistent UX (CSV upload, per-file response, idempotent).
4. Live operator dashboard with key metrics and a queue of intervention work.
5. Real-time push (WebSocket) for status changes operators care about.
6. Single outbound webhook surface (Zapier) with retry policy.

## 4. Non-goals

- A full BI / analytics platform (counts only).
- Public API surface (this is internal).
- Custom report builder UI.

## 5. Sub-modules

### 5.1 Auth (`auth`)

- JWT bearer with refresh.
- SSO integration (Google Workspace or similar) — V1 may use static seeded users; SSO in V1.1.
- Roles: `admin`, `ops`, `viewer`.
- Guards composed at controller level: `@Roles('admin')`, `@Roles('ops','admin')`, etc.
- Webhook signature guard for SiteFlow / carrier callbacks; PACE-proxy basic-auth guard.
- Endpoints: `POST /auth/login`, `POST /auth/refresh`, `POST /auth/logout`, `GET /auth/me`.

### 5.2 SKU catalog (`skus`)

- Authoritative product catalog with pricing service.
- Entity `GovDocsSku`: code (unique), description, sizeFormat, mediaType, sheetCount, weight, thickness, isDuplex, isActive, basePriceCents, posterCheckEnabled.
- Endpoints:
  - `GET /skus`, `GET /skus/:code`, `POST /skus`, `PUT /skus/:code`, `DELETE /skus/:code` (admin).
  - `GET /skus/:code/pricing` returns derived fields (price/weight/sheet count).
- `SkuPricingService` computes derived fields from base inputs; reused by the SKU bulk-import path.

### 5.3 Customers (`customers`)

- Thin CRUD over `Customer` entity (code, name, billing address, posterCheckEnabled flag).
- Endpoints: `GET /customers`, `GET /customers/:code`, `POST /customers`, `PUT /customers/:code`.
- Admin-only mutations.

### 5.4 Data imports (`data-imports`)

Bulk admin operations on existing data. All endpoints route through one `BulkUpdateRequestHandler` configured per route.

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/data-imports/skus` | XLSX SKU bulk import (uses `node-xlsx`; runs through `SkuPricingService`). |
| `POST` | `/data-imports/update/sales-order-data` | Update insert_method / version / poster_check_code. |
| `POST` | `/data-imports/transaction-values` | Update transaction_name / transaction_id (CASE WHEN). |
| `POST` | `/data-imports/update-poster-check-codes` | Per-sales-order poster check codes. |
| `POST` | `/data-imports/update-order-tracking-from-postback` | Cross-file dedup keep-last; update tracking + 3rd-party account. |
| `POST` | `/data-imports/update-order-version-from-csv` | Cross-file dedup keep-first; update version. |
| `POST` | `/data-imports/order-quantities-report` | Aggregate input CSV → return summary CSV (read-only). |

All non-XLSX paths use shared `CsvProcessorService` + `CsvValidationService`. Bulk DB writes via shared `BulkUpdateHelper`. Activity-log import job lifecycle.

### 5.5 Dashboard (`dashboard`)

- Aggregated read-only counts: active jobs, jobs by status, today's shipments, open returns, postback file status, queue health.
- Single endpoint `GET /dashboard/overview` returning a typed payload.
- Cached for 30s; bust on relevant events.

### 5.6 Realtime (`realtime`)

- WebSocket gateway (`/realtime`) authenticated via JWT.
- Subscribes clients to typed events (`JobStatusChangedEvent`, `OrderStatusChangedEvent`, `ShipmentStatusChangedEvent`).
- Broadcasts a minimal payload (entity id + new status); UI fetches details on click.

### 5.7 Notifications (`notifications`)

- Thin wrapper over the shared `ZapierWebhookService` for status/error notifications used by cron jobs (returns).
- Future: email/slack adapters behind the same interface.

### 5.8 Shared infrastructure (`shared`)

A single package providing:
- `CsvProcessorService` (csv-parse wrapper, BOM-stripping, streaming).
- `CsvValidationService` (schema-driven row validator).
- `BulkUpdateHelper` (CASE WHEN / VALUES bulk SQL).
- `S3Service` (`putS3Object` for client buckets, `uploadToWGBucket` for archive, `getPreSignedUrl`).
- `ZapierWebhookService` (FIRE_AND_FORGET / RETRY_3X policies).
- `ActivityLogService` (single audit-log writer).
- `events/status-events.ts` (typed status events).
- `BaseQueueProcessor` (optional shared retry/logging base, low priority).

### 5.9 Web UI (`apps/web`)

- React + Vite SPA.
- Pages: Login, Dashboard, Jobs (list + detail), Sales Orders (list + detail + tracking edit), Shipments, Returns, Postback Files, SKUs, Customers, Admin (Users, Settings).
- Live updates via the realtime gateway.
- All API calls go through a typed client generated from the OpenAPI spec.
- Strictly internal — internal-only deployment, behind SSO.

## 6. Cross-cutting standards (mandatory across all modules)

- Every CSV ingest uses `CsvProcessorService` + `CsvValidationService` — no direct `csv-parse` imports.
- Every Zapier outbound uses `ZapierWebhookService` — no hardcoded URLs.
- Every status mutation emits a typed event from `shared/events`.
- Every business mutation writes an `ActivityLog` entry.
- Every queue processor extends `BaseQueueProcessor` (when implemented).

## 7. Non-functional requirements

- p95 dashboard endpoint < 500 ms.
- p95 SKU lookup < 50 ms (cached).
- Auth refresh works seamlessly (silent renewal in UI).
- Real-time push end-to-end < 2s from event emit.
- Bulk admin imports of 50k rows < 60s.

## 8. Acceptance criteria

- Direct `csv-parse` imports outside `shared/` fail a CI lint rule.
- Hardcoded `hooks.zapier.com` URLs fail a CI lint rule.
- A new module added without an `ActivityLogService` injection in any state-mutating service is flagged in code review (documented standard, not enforced by CI in V1).
- Role enforcement: a `viewer` cannot trigger any mutation endpoint and the response is 403, not 401.

## 9. Open questions

- Migration plan from legacy seeded users to SSO — V1 vs V1.1.
- Whether to ship the queue dashboard (`/admin/queues`) on day one or behind a feature flag.
- Caching layer choice (Redis is already required; reuse it).
