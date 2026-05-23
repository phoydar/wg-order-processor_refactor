# PRD 04 — Postback & Invoicing

**Parent:** [00-master.md](00-master.md)
**Module:** `postback`

## 1. Problem

The upstream system that sends us orders also receives "postback" CSV files containing shipped/posted orders for invoicing reconciliation. We must:
- Generate a daily postback CSV from orders with completed shipments.
- Upload the CSV to two places: a client-shared S3 bucket and our archival bucket.
- Generate per-line `InvoiceItem` records for finance.
- Re-issue or correct postbacks when needed.

## 2. Users & primary workflows

- **Cron / Ops** triggers the daily postback at the configured cutoff time.
- **Finance** views generated `InvoiceItem` records and reconciles against PACE.
- **Ops Coordinator** can re-run a daily postback with custom date range and retry failed invoice-item generation jobs.

## 3. Goals

1. Daily delivery of postback CSV with all eligible shipped orders.
2. Strict validation: every order must have a `posterCheckCode` if `posterCheckEnabled`.
3. Dual S3 upload (client bucket, archive bucket) plus Zapier signal for downstream automation.
4. Async invoice-item generation via queue, with synchronous fallback if queue unavailable.
5. Idempotency: re-running for the same orders does not create duplicate invoice items.

## 4. Non-goals

- Generating actual customer invoices (downstream system does that — we only feed it line items).
- FTP delivery (V1 is S3 + Zapier only).
- Real-time invoice generation per order (batch by file is sufficient).

## 5. Functional requirements

### 5.1 Endpoints

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/postback-file/submit` | Generate + upload + queue invoice items for current cutoff. |
| `GET` | `/postback-file/submit/daily` | Manual trigger with date range query. |
| `POST` | `/postback-file/upload` | Upload existing CSV (re-issue / historical). |
| `POST` | `/postback-file/upload/invoice-items` | Direct invoice-item CSV upload. |
| `POST` | `/postback-file/upload/invoice-items-from-postback` | Parse postback CSV, generate invoice items from it. |
| `POST` | `/postback-file/upload/status/update` | Upload CSV → update SalesOrder statuses. |
| `POST` | `/postback-file/upload/shipdate/update` | Upload CSV → update SalesOrder ship dates. |
| `GET` | `/postback-file/signed-url?fileName=…` | Pre-signed S3 URL for download. |
| `GET` | `/postback-file` | List all postback files. |
| `GET` | `/postbacks/invoice-items/by-sales-order/:n` | Retrieve invoice items per sales order. |
| `GET` | `/postbacks/preview/today` | Preview the data that would be in today's postback (filter by SLA, jobNumber, version). |

### 5.2 Postback generation pipeline

1. Query eligible `SalesOrder`s — status SHIPPED, ship date in window, posterCheckCode present where required.
2. Validate `posterCheckCode` presence (hard error: stop and surface).
3. Build CSV in-memory via `csv-writer` (~27 columns: sales order #, items, ship-to, tracking, costs).
4. **Dual S3 upload:**
   - Client bucket (`wallace/wallace-uploads/`) via `S3Service.putS3Object` (assumed-role credentials).
   - Archive bucket (`public/govdocs/postback-files/`) via `S3Service.uploadToWGBucket` (cloudfront-fronted).
5. On client-bucket success: bulk-update SalesOrders → `POSTED`.
6. On archive success: signed URL + Zapier post (`postbackFile` webhook, fire-and-forget).
7. Persist `PostbackFile` row, status PENDING → GENERATED → SENT (or FAILED).
8. Enqueue invoice-item generation (Bull queue `invoice-items`, job `generate`, 3 retries / 10s exponential).
9. If queue is unhealthy: synchronous fallback executes the same generator (circuit-breaker — explicitly logged).

### 5.3 Invoice-item generation

`generateInvoiceItemsForPostedBackOrders(salesOrderNumbers, postbackFileName)`:
1. Bulk-load `SalesOrder`s with `orderLines` and `shipments`.
2. Bulk-load `GovDocsSku` catalog rows.
3. Per sales order, emit:
   - One `InvoiceItem` per order line (SKU, quantity, unit price, computed totals).
   - One envelope item (`GOVD-ENVELOPE`, fixed $2.45).
   - One poster-check item if enabled (`GOVD-POSTERCHECK`, fixed $0.28).
4. Save in batches of 100 via `InvoiceItemRepository.saveBatch`.
5. Activity-log JOB_COMPLETED / JOB_FAILED.

Idempotency: pre-load existing invoice items by `salesOrderNumber`; if any exist for the file, skip-or-update per policy (default: skip with warning).

### 5.4 Status machine

`PostbackFile`: `PENDING` → `GENERATED` → `SENT` (success) or `FAILED`.

## 6. Domain model

| Entity | Notes |
|---|---|
| `PostbackFile` | fileName, status, s3KeyClient, s3KeyArchive, signedUrl, createdAt, errorMessage. |
| `InvoiceItem` | salesOrderNumber, sku, description, quantity, unitPrice, totalPrice, postbackFileName?, posterCheckCode? — owned by postback module. |

## 7. Cross-feature contracts

- Listens: optional on `JobStatusChangedEvent → Complete` (for triggering automated postback at job complete, if policy demands).
- Reads: `SalesOrder`, `OrderLine`, `Shipment`, SKU catalog.
- Writes: `SalesOrder.status` (sets POSTED), `PostbackFile`, `InvoiceItem`.
- External: dual S3, Zapier (`postbackFile` webhook).

## 8. Non-functional requirements

- Daily postback for ~5,000 orders: < 5 min end-to-end (CSV gen + upload + queue + invoice items).
- Zapier post fire-and-forget: errors logged, do not block the main flow.
- All S3 paths configured by env vars.
- Files retained in archive bucket for 7 years; client bucket retention per client agreement.

## 9. Acceptance criteria

- Triggering postback twice for the same date range produces two `PostbackFile` rows but does not duplicate invoice items.
- Failure of the archive bucket upload does not block the client bucket upload (or vice versa); each path's success/failure is independent and retryable.
- Queue-down scenario: synchronous fallback runs and is clearly logged + emits a `postback.queue.unavailable` metric.
- Re-running for orders missing `posterCheckCode` returns a 400 with the offending sales order numbers.

## 10. Open questions

- Whether automated daily cron should live here or in PRD 06 (admin/scheduling). Default: here (the cron is domain-specific).
- Whether to retire the synchronous fallback once Bull is provisioned with HA Redis. Default: keep as a safety net with metric.
- Whether legacy historical postback uploads need a separate role/permission gate (admin-only).
