# postback — Flowchart

## Sources
- `apps/api/src/postback/postback.module.ts:1-46`
- `apps/api/src/postback/domain/invoice-item.entity.ts:1-90`
- `apps/api/src/postback/domain/entities/postback-file.entity.ts:1-113`
- `apps/api/src/postback/application/postback-file.service.ts:1-150, 595-1921`
- `apps/api/src/postback/infrastructure/queues/invoice-items-queue.service.ts:1-66`
- `apps/api/src/postback/infrastructure/queues/invoice-items.processor.ts:1-87`
- `apps/api/src/postback/infrastructure/controllers/postback-file.controller.ts:1-281`
- `apps/api/src/postback/infrastructure/controllers/postback.controller.ts:1-121`
- `apps/api/src/postback/infrastructure/repositories/invoice-item.repository.ts:1-93`

## Key Findings

**Entity ownership confirmed:** `InvoiceItem` `@Entity('invoice_items')` lives at `apps/api/src/postback/domain/invoice-item.entity.ts:3` — owned by **postback** (not orders, not invoices).

**Primary path:**
1. `POST /postback-file/submit` (postback-file.controller.ts:254) → `PostbackFileService.submitPostbackFile` (postback-file.service.ts:236) / `handleGenerateAndSendPostbackCsv` (:595).
2. `_processOrderBatch` (:927) — filters orders, validates `posterCheckCode`, writes CSV via `csv-writer` (:1081).
3. **Dual-bucket S3 upload:**
   - Client bucket `wallace/wallace-uploads/` via `S3Service.putS3Object` (:1172) — also flips `SalesOrder.status` → POSTED (:1197).
   - Archive bucket `public/govdocs/postback-files/` via `S3Service.uploadToWGBucket` (:1297) — generates signed URL → POST to Zapier webhook (`ZAPIER_POSTBACK_FILE_WEBHOOK_URL`) (:1325-1387). Fire-and-forget; no retry.
4. **Queue enqueue:** `InvoiceItemsQueueService.queueInvoiceItemGeneration` (postback-file.service.ts:1216) → Bull queue `invoice-items` job `generate` (3 retries, 10s exponential backoff). Synchronous fallback at :1227 if queue unavailable.
5. **Queue processor:** `InvoiceItemsProcessor.@Process('generate')` (invoice-items.processor.ts:24) → `PostbackFileService.generateInvoiceItemsForPostedBackOrders` (:1650) — bulk-loads SalesOrder + GovDocsSku, builds InvoiceItems (one per order line + envelope `GOVD-ENVELOPE` $2.45 + optional postercheck `GOVD-POSTERCHECK` $0.28), saves in batches of 100 via `InvoiceItemRepository.saveBatch` (:1912). Logs `JOB_COMPLETED` / `JOB_FAILED` activity.

**Status machine:** `PostbackFile`: PENDING → GENERATED → SENT (postback-file.entity.ts:4-9), or FAILED.

**No FTP path** — all delivery is S3 + Zapier (webhook is fire-and-forget; no retry on Zapier failure).

## Mermaid

```mermaid
flowchart TD
  E1["POST /postback-file/submit<br/>postback-file.controller.ts:254"] --> S1["PostbackFileService.submitPostbackFile<br/>postback-file.service.ts:236"]
  E2["GET /postback-file/submit/daily<br/>postback-file.controller.ts:219"] --> S2["handleGenerateAndSendPostbackCsv<br/>postback-file.service.ts:595"]
  E3["POST /postbacks/send<br/>postback.controller.ts:65"] --> S3["_processOrderBatch<br/>postback-file.service.ts:927"]
  S1 --> S3
  S2 --> S3

  S3 --> Q1["Filter orders + validate posterCheckCode<br/>:963"]
  Q1 --> CW["csv-writer.writeRecords<br/>:1081"]
  CW --> U1["S3.putS3Object client bucket<br/>:1172"]
  CW --> U2["S3.uploadToWGBucket archive<br/>:1297"]
  U1 --> SO[("DB SalesOrder.status=POSTED<br/>:1197")]
  U1 --> PF[("DB PostbackFile GENERATED→SENT<br/>postback-file.entity.ts")]
  U2 --> Z["POST Zapier webhook (fire-and-forget)<br/>:1325"]
  U1 --> QE["InvoiceItemsQueueService.queueInvoiceItemGeneration<br/>:1216"]
  QE --> BQ[(Bull queue invoice-items)]
  BQ --> P1["InvoiceItemsProcessor @Process generate<br/>invoice-items.processor.ts:24"]
  P1 --> G1["generateInvoiceItemsForPostedBackOrders<br/>postback-file.service.ts:1650"]
  G1 --> L1["Bulk-load SalesOrder w/ orderLines+shipments<br/>:1691"]
  G1 --> L2["Bulk-load GovDocsSku<br/>:1709"]
  L1 --> B1["Build InvoiceItem rows (line/envelope/postercheck)<br/>:1808-1905"]
  L2 --> B1
  B1 --> SV[("InvoiceItemRepository.saveBatch (100/batch)<br/>:1912 → DB invoice_items")]
  P1 --> AL["ActivityLogService<br/>JOB_COMPLETED / JOB_FAILED"]
```

## External Dependencies
- `orders.SalesOrder` (read/write status) — postback-file.service.ts:37, 1197
- `orders.GovDocsSku` (read pricing/sheets) — postback-file.service.ts:38, 1709
- `shared.S3Service.putS3Object / uploadToWGBucket` — :1172, :1297
- `shared.CsvProcessorService` (reverse path: parse uploaded postback CSVs)
- `shared.ActivityLogService.logPostbackFileActivity`
- External: Zapier webhook `ZAPIER_POSTBACK_FILE_WEBHOOK_URL`

## Confidence & Gaps
- HIGH on queue + dual S3 upload + InvoiceItem generation.
- Zapier webhook has no retry; silent failure possible.
- `postbackFileName` optional in invoice-item generation — unclear when intentional.
