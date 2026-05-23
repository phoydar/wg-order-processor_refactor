# Duplication Report — Phase 2

Synthesized from two parallel Phase 2 subagents (within-feature + cross-feature). Every claim cites ≥2 `file:line` evidence locations.

## TL;DR — Top consolidation candidates

| # | Concern | Severity | Verdict |
|---|---------|----------|---------|
| 1 | `ShipmentCreatorService` lives in both `orders` and `shipping` | HIGH — both actively used | Accidental |
| 2 | PACE job-orchestration sequence implemented twice | HIGH — both run on different triggers | Accidental |
| 3 | Zapier webhook outbound — 3 inconsistent retry strategies and hardcoded URLs | HIGH — silent failures | Accidental |
| 4 | Bulk update endpoints in data-imports share a 6-step scaffold | MEDIUM | Accidental scaffold reuse |
| 5 | Raw SQL bulk update (CASE WHEN / VALUES) duplicated across shipping + data-imports | MEDIUM | Accidental |
| 6 | CSV parsing centralized but validation fragmented (controller / service / use-case) | MEDIUM | Drift |
| 7 | Bull queue scaffold duplicated between siteflow and postback queues | LOW | Accidental, low ROI |
| 8 | Status-change event names + emitters are inconsistent across modules | MEDIUM | No shared schema |
| 9 | `ActivityLogService` adoption is partial — shipping/siteflow/data-imports skip it | MEDIUM | Enforcement gap |
| 10 | Postback synchronous fallback mirrors queue logic | NONE | Legitimate circuit-breaker |
| 11 | SiteFlow sub-batch handlers are stub scaffolds | NONE | Legitimate — TODOs |

---

## 1. ShipmentCreatorService duplication (CROSS-FEATURE)

Two near-identical services with overlapping consumers.

**Evidence:**
- `apps/api/src/shipping/domain/services/shipment-creator.service.ts:12,60` — exported via `apps/api/src/shipping/shipping-core.module.ts:31`. Consumed in `apps/api/src/shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts`.
- `apps/api/src/orders/domain/services/shipment-creator.service.ts:12,75` — provided by `apps/api/src/orders/orders.module.ts:100`. Consumed in `apps/api/src/orders/application/use-cases/mark-sales-order-as-shipped.use-case.ts:92`. Also imported into `apps/api/src/jobs/jobs.module.ts:75`.

**Divergence:** Comments are word-for-word identical. The `orders` variant adds `mapCarrierService` (lines 23-36) and a `shipmentData.jobNumber` fallback (lines 98-100); shipping variant lacks both.

**Verdict:** Accidental duplication (likely copy-paste with subsequent ad-hoc helper additions on the orders side).

**Consolidation hint:** Move `mapCarrierService` into the shipping version, delete the orders copy, and rebind `orders.module.ts:100` and `jobs.module.ts:75` to the shipping export.

---

## 2. PACE job orchestration duplication (CROSS-FEATURE)

Same sequence walked from two entry points.

**Evidence:**
- `apps/api/src/pace/application/use-cases/process-pace-parts.use-case.ts:23,89,132,201,257` — triggered by `POST /api/v1/pace/job/:jobNumber` (pace.controller.ts:11). Reads `{jobNumber}_PACE_parts.json`.
- `apps/api/src/jobs/application/handlers/job-parts-created.handler.ts:27,87,129,141,156` — `@OnEvent('job.parts.saved')`. Reads JobPart entities.

**Divergence:** Input source differs (file vs DB). Otherwise: createInitialJob → createJobPart loop → updateJobStatus 'O' → updateJobPartProductionStatus loop is identical. No idempotency check between paths — running both would double-create parts in PACE.

**Verdict:** Accidental duplication. Two paths exist because nobody decided which to retire.

**Consolidation hint:** Extract `PaceJobOrchestrationService` taking an input-provider (file or repository) strategy; both entry points become 3-line adapters. Or pick one trigger (event-driven recommended) and delete the other.

---

## 3. Zapier webhook outbound — inconsistent retry & hardcoded URLs (CROSS-FEATURE)

Three retry patterns coexist; URLs are sometimes env-vars, sometimes hardcoded.

**Evidence — fire-and-forget (no retry):**
- `apps/api/src/postback/application/postback-file.service.ts:1325` — `ZAPIER_POSTBACK_FILE_WEBHOOK_URL`
- `apps/api/src/siteflow/application/services/print-ready-polling.service.ts:207` — hardcoded `hooks.zapier.com/.../u9nlrxv/`
- `apps/api/src/shared/.../missing-poster-skus-webhook.service.ts:53` — hardcoded `.../ujybkka/`

**Evidence — exponential backoff retry x3:**
- `apps/api/src/returns/application/services/weekly-returns-report.service.ts:231` — `ZAPIER_RETURNS_REPORT_WEBHOOK_URL`
- `apps/api/src/orders/.../zapier-webhook.service.ts:79` — hardcoded `.../udgntt3/`

**Evidence — adapter-level retry:**
- `apps/api/src/pace/infrastructure/adapters/pace-order.adapter.ts:289,551` — `ZAPIER_JOB_OPEN_WEBHOOK_URL` posted from inside `updateJobStatus`.

**Verdict:** Accidental. No shared abstraction; each feature picked its own pattern. Several silent-failure paths exist.

**Consolidation hint:** `shared.ZapierWebhookService` with an explicit `WebhookRetryPolicy` (FIRE_AND_FORGET | RETRY_3X). Move all hardcoded URLs to env-vars. Single error-logging point.

---

## 4. Data-imports bulk-update scaffold duplication (WITHIN-FEATURE)

Three endpoints share a 6-step pattern.

**Evidence (all `apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts`):**
- `updatePosterCheckCodes` — :138, parsing :148, validation :164-174, repo call :223
- `updateOrderTrackingFromPostback` — :264, parsing :291, validation :308-323, repo call :400
- `updateOrderVersionFromCsv` — :432, parsing :459, validation :477-487, repo call :569

**Pattern:** parse CSV → unique sales-order map → existence check → bulk update repo call. Only the dedup strategy varies (per-file / cross-file keep-first / cross-file keep-last).

**Verdict:** Accidental scaffold reuse. Validation lives in the controller — anti-pattern.

**Consolidation hint:** Generic `BulkUpdateRequestHandler<T>` taking parser, dedup strategy, and bound repo method. Move validation out of the controller.

---

## 5. Raw SQL bulk update duplicated across shipping + data-imports (CROSS-FEATURE)

**Evidence:**
- `apps/api/src/shipping/application/use-cases/process-imb-tracking-csv.use-case.ts:160-175` — CASE WHEN, batches of 500.
- `apps/api/src/data-imports/domain/services/sales-order-data-import.service.ts:151-168` — VALUES FROM, batches of 2000.
- `apps/api/src/data-imports/domain/services/transaction-columns-data-import.service.ts:143-170` — CASE WHEN.

**Divergence:** Different SQL approaches but each re-implements: batching, escape (`'` → `''`), error handling.

**Verdict:** Accidental duplication.

**Consolidation hint:** `shared.BulkUpdateHelper` with `bulkUpdateByCaseWhen()` and `bulkUpdateByValues()` methods.

---

## 6. CSV parsing unified, validation fragmented (CROSS-FEATURE)

Parsing is good; validation is not.

**Parsing — single wrapper:**
- `apps/api/src/shared/services/csv-processor.service.ts:18` — `csv-parse` wrapper used by `orders.ProcessOrderFileUseCase:54`, `data-imports.SalesOrderDataImportService:37`, `data-imports.TransactionColumnsDataImportService:30`, `postback.PostbackFileService` (parsing branches).

**Outliers (parse without wrapper):**
- `apps/api/src/shipping/application/use-cases/process-imb-tracking-csv.use-case.ts:79` — uses `csv-parse` directly, bypassing the shared wrapper.

**Validation — three styles:**
- HTTP controller inline: `data-imports.controller.ts:164-174, 308-323, 477-487, 625-670`.
- Domain service: `orders.OrderValidationService` (called from validate-order-file.use-case.ts:21).
- Inline in use-case: `shipping.ProcessImbTrackingCsvUseCase:97-151`.

**Verdict:** Drift. Parsing was unified after the fact; validation never was.

**Consolidation hint:** Add `shared.CsvValidationService` with pluggable schema; route shipping IMB through `CsvProcessorService`; pull data-imports validation out of the controller.

---

## 7. Bull queue scaffold duplication (CROSS-FEATURE)

**Evidence:**
- `apps/api/src/siteflow/infrastructure/queues/webhook.service.ts:14` + `webhook.processor.ts:7` — Bull `siteflow-webhooks`, 3 retries, ~10 `@Process` handlers.
- `apps/api/src/postback/infrastructure/queues/invoice-items-queue.service.ts:14` + `invoice-items.processor.ts:14` — Bull `invoice-items`, 3 retries with 10s backoff, single `@Process('generate')`.

**Verdict:** Accidental duplication of setup boilerplate. Low ROI to consolidate; pattern is fine.

**Consolidation hint:** Optional `shared.BaseQueueProcessor` with shared retry/logging. Skip if effort outweighs cleanup gain.

---

## 8. Status-change events — inconsistent schema (CROSS-FEATURE)

**Evidence:**
- Job: `apps/api/src/jobs/domain/services/job-status.service.ts:49` emits `job.status.changed`.
- Order: `apps/api/src/siteflow/application/use-cases/handle-siteflow-webhook.use-case.ts:93` emits `order.status.printready`. Listener `apps/api/src/siteflow/application/handlers/siteflow-order-status-printready.handler.ts:95` posts Zapier; `apps/api/src/realtime/gateways/job-status.gateway.ts:222` also listens — possibly double-handling.
- Shipment: no event emitted at all (Shipment creation in `shipping/.../handle-shipment-shipped-webhook.use-case.ts` writes to DB but emits nothing).
- Workflow events: `siteflow.orders.submitted`, `siteflow.orders.created`, `job.parts.saved` — disparate naming.

**Verdict:** No shared event schema. Risk of parallel handling and missing audit trail for shipments.

**Consolidation hint:** Define `shared.events` module with typed payloads and `{entity}.status.{newStatus}` naming. Force shipment status changes through a single emitter.

---

## 9. ActivityLogService adoption gap (CROSS-FEATURE)

**Adopters (≥2 confirmed):** `postback.PostbackFileService:46`, `postback.InvoiceItemsProcessor:20`, `returns.WeeklyReturnsReportService:9`, `jobs.JobStatusService:42`, `shared.AzureBlobService:33`.

**Non-adopters:** shipping (webhook handler), siteflow (webhook handlers), data-imports.

**Verdict:** Not duplication; enforcement gap. Critical paths (shipment creation from webhook, SiteFlow status updates) lack audit trail.

**Consolidation hint:** Either a `@LogActivity(type)` decorator or a lint rule. Backfill in shipping/siteflow.

---

## 10. (Legitimate) Postback synchronous fallback

**Evidence:** `postback-file.service.ts:1227` (sync fallback) calls the same method as `invoice-items.processor.ts:36` (queue path) — both invoke `generateInvoiceItemsForPostedBackOrders` (postback-file.service.ts:1650).

**Verdict:** Legitimate circuit-breaker for queue unavailability. **No action.**

---

## 11. (Legitimate) SiteFlow sub-batch handler stubs

**Evidence:** `apps/api/src/siteflow/infrastructure/queues/webhook.processor.ts:115-149` and `handle-siteflow-webhook.use-case.ts:103-112` — stubs that route to a generic `captureWebhookEvent`.

**Verdict:** Legitimate scaffold for partly-implemented event types. **No action**; revisit when product decides each handler's behavior.

---

## Confidence & Gaps

- HIGH confidence on findings 1, 2, 3, 4, 5, 7, 8 (direct code citations).
- MEDIUM on 6, 9 (correlation + partial grep).
- Not read: `apps/api/src/shipping/application/use-cases/process-fedex-billing-csv.use-case.ts` (assumed symmetric to UPS).
- Not read end-to-end: `apps/api/src/realtime/gateways/job-status.gateway.ts` — confirmed listener but full handler logic unread.
