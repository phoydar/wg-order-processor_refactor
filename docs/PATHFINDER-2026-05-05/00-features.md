# Feature Inventory — WG Order Processor Monorepo

Generated: 2026-05-05 (Pathfinder Phase 0)

Repo: npm workspace monorepo
- `apps/api` — NestJS backend (DDD: domain/application/infrastructure)
- `apps/web` — React frontend

## Features

### 1. orders — Core Order Processing
- **Entry:** `apps/api/src/orders/orders.module.ts:60`
- **HTTP:** `apps/api/src/orders/infrastructure/http/v1/orders.controller.ts`
- **Core dir:** `apps/api/src/orders/` (domain, application, infrastructure)
- **Purpose:** CSV bulk order ingestion, validation, asset verification, sales order lifecycle.

### 2. jobs — Production Job Management
- **Entry:** `apps/api/src/jobs/jobs.module.ts:43`
- **Core dir:** `apps/api/src/jobs/`
- **Purpose:** Job sequencing, status tracking, summary generation; bridge between orders and PACE.

### 3. shipping — Multi-Carrier Shipping & Fulfillment
- **Entry:** `apps/api/src/shipping/shipping.module.ts:30`
- **Core dir:** `apps/api/src/shipping/` (UPS/FedEx/USPS adapters, IMB tracking)
- **Purpose:** Shipment creation, label generation, tracking, billing CSV processing.

### 4. siteflow — Production Workflow ERP Integration
- **Entry:** `apps/api/src/siteflow/siteflow.module.ts:22`
- **Core dir:** `apps/api/src/siteflow/` (webhook handlers, resubmit, print-ready polling)
- **Purpose:** Bi-directional sync with SiteFlow; webhook processing.

### 5. pace — PACE ERP Integration
- **Entry:** `apps/api/src/pace/pace.module.ts:14`
- **Core dir:** `apps/api/src/pace/`
- **Purpose:** PACE order creation/update, parts sync, shipment cost mapping, legacy proxy.

### 6. postback — Invoice File Processing
- **Entry:** `apps/api/src/postback/postback.module.ts:18`
- **Core dir:** `apps/api/src/postback/`
- **Purpose:** Invoice item queue processing, postback file upload/retrieval (S3), invoice tracking.

### 7. data-imports — Bulk Data Ingestion
- **Entry:** `apps/api/src/data-imports/data-imports.module.ts:13`
- **Core dir:** `apps/api/src/data-imports/`
- **Purpose:** Bulk CSV imports for SKUs, sales orders, transaction columns.

### 8. returns — Returns & Weekly Reporting
- **Entry:** `apps/api/src/returns/returns.module.ts:24`
- **Core dir:** `apps/api/src/returns/`
- **Purpose:** Return reasons, sales order normalizer, cron-driven weekly returns reports.

### 9. auth — Authentication & RBAC
- **Entry:** `apps/api/src/auth/auth.module.ts:16`
- **Purpose:** JWT auth, role guards, permission-based data filtering.

### 10. skus — Product Catalog
- **Entry:** `apps/api/src/skus/skus.module.ts:18`
- **Purpose:** SKU CRUD, gov-doc pricing config.

### 11. dashboard — Aggregated Metrics
- **Entry:** `apps/api/src/dashboard/dashboard.module.ts:9`
- **Purpose:** Cross-domain count aggregation for dashboard UI. (Thin read-only feature.)

### 12. customers — Customer CRUD
- **Entry:** `apps/api/src/customers/customers.module.ts:8`
- **Purpose:** Customer record storage. (Thin CRUD.)

### 13. invoices — Invoice Status Marking
- **Entry:** `apps/api/src/invoices/invoices.module.ts:8`
- **Purpose:** Mark sales orders / jobs / batches as invoiced. (Thin feature.)

### 14. web-ui — React Frontend
- **Entry:** `apps/web/src/main.tsx`, pages under `apps/web/src/pages/`
- **Purpose:** Single-page admin interface for orders, jobs, shipments, returns, postback files.

## Cross-cutting (not standalone features)
- `apps/api/src/shared/` — logging, S3, FTP, queue helpers, base entities
- `apps/api/src/repositories/` — TypeORM repository implementations
- `apps/api/src/realtime/` — websocket / signaling
- `apps/api/src/notifications/` — Zapier / email
- `apps/api/src/cli/`, `cli.ts`, `cli.module.ts` — operational tooling

## Boundary Ambiguities (flagged for Phase 2 attention)
1. **Orders ↔ Shipping**: `ShipmentCreatorService` lives in `orders` but is consumed by `shipping`. Likely consolidation candidate.
2. **Orders / Jobs / Siteflow cycle**: Order → Jobs → SiteFlow webhooks → Order status — verify event direction.
3. **Postback ↔ Orders**: Who owns `InvoiceItem`?
4. **Data-imports ↔ Orders/SKUs**: forwardRef bidirectional — likely duplicated parsing layers.
5. **Pace ↔ Jobs**: Event-driven coupling via handlers (not direct module import).

## Phase 1 scope decision
Detailed flowcharts will be produced for the 8 core workflow features that drive the business pipeline:
**orders, jobs, shipping, siteflow, pace, postback, data-imports, returns**.

Auth, skus, dashboard, customers, invoices, and web-ui are read/CRUD-thin or supporting; they will be referenced as call-outs from the core flowcharts rather than fanned out individually.
