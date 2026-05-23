# data-imports — Flowchart

## Sources
- `apps/api/src/data-imports/data-imports.module.ts:1-24`
- `apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts:1-737`
- `apps/api/src/data-imports/domain/services/sku-import.service.ts:1-282`
- `apps/api/src/data-imports/domain/services/sales-order-data-import.service.ts:1-272`
- `apps/api/src/data-imports/domain/services/transaction-columns-data-import.service.ts:1-184`
- `apps/api/src/shared/services/csv-processor.service.ts:1-47`
- `apps/api/src/orders/application/use-cases/process-order-file.use-case.ts:1-133`

## Key Findings

**Endpoints:**
1. `POST /data-imports/skus` (:37) — XLSX SKU bulk import via `node-xlsx` → `SkuImportService.processXlsxFile` (sku-import.service.ts:22).
2. `POST /data-imports/update/sales-order-data` (:65) — `SalesOrderDataImportService.processCsvFile` (with `queryRunner.startTransaction`, batch=2000, raw SQL VALUES updates of `insert_method`/`version`/`poster_check_code`).
3. `POST /data-imports/transaction-values` (:100) — `TransactionColumnsDataImportService.processCsvFile` (batch=500, CASE WHEN bulk update).
4. `POST /data-imports/update-poster-check-codes` (:138).
5. `POST /data-imports/update-order-tracking-from-postback` (:264) — multi-file, global dedup map.
6. `POST /data-imports/update-order-version-from-csv` (:432) — multi-file, global dedup keep-first.
7. `POST /data-imports/order-quantities-report` (:601) — aggregates and returns CSV string.

**CSV parsing is unified:** All CSV-handling endpoints route through `CsvProcessorService.processFile` (shared/services/csv-processor.service.ts:18, `csv-parse` library). Same wrapper used by orders' `ProcessOrderFileUseCase` (process-order-file.use-case.ts:54). **No CSV parser duplication.**

**Coupling smell:** Inline CSV row validation lives in the controller (data-import.controller.ts:164-174, 308-323, 477-487, 625-670) instead of services — inconsistent layering.

**forwardRef coupling:** data-imports.module.ts:17-18 forwardRefs to OrdersModule and SkusModule; line 15 directly imports `GovDocsSku` and `SalesOrder` entities. `SkuImportService` depends on `ZapierWebhookService` (orders) and `SkuPricingService` (skus).

## Mermaid

```mermaid
flowchart TD
  C["DataImportController<br/>data-import.controller.ts:25"]

  C -->|POST /skus :37| SI["SkuImportService.processXlsxFile<br/>sku-import.service.ts:22"]
  SI --> XLS["node-xlsx parse<br/>sku-import.service.ts:31"]
  XLS --> SM["mapRowToSku<br/>:202"]
  SM --> SP["skus.SkuPricingService.calculateSkuFields<br/>:99"]
  SP --> SR[("DB GovDocsSku<br/>:118")]
  SR --> ZW["orders.ZapierWebhookService.sendSkusBulkCreatedWebhook<br/>:152"]

  C -->|POST /update/sales-order-data :65| SO["SalesOrderDataImportService.processCsvFile<br/>sales-order-data-import.service.ts:23"]
  SO --> CP["shared CsvProcessorService.processFile<br/>csv-processor.service.ts:18"]
  CP --> SOV["validate + map insert_method<br/>sales-order-data-import.service.ts:55"]
  SOV --> SOB["batch 2000 SQL UPDATE<br/>:151"]
  SOB --> SOD[("DB sales_orders<br/>insert_method, version, poster_check_code")]

  C -->|POST /transaction-values :100| TC["TransactionColumnsDataImportService.processCsvFile<br/>transaction-columns-data-import.service.ts:21"]
  TC --> CP
  TC --> TCV["batch 500 CASE WHEN UPDATE<br/>:163"]
  TCV --> SOD

  C -->|POST /update-poster-check-codes :138| PCC["CsvProcessor + bulkUpdatePosterCheckCodes<br/>:223"] --> SOD
  C -->|POST /update-order-tracking-from-postback :264| TR["multi-file dedup + bulkUpdateTrackingNumbers<br/>:400"] --> SOD
  C -->|POST /update-order-version-from-csv :432| VR["multi-file dedup + bulkUpdateVersions<br/>:569"] --> SOD
  C -->|POST /order-quantities-report :601| QR["Aggregate + escapeCsv<br/>:684"] --> RES["HTTP CSV response"]

  CP -.same wrapper.-> O["orders.ProcessOrderFileUseCase<br/>process-order-file.use-case.ts:54"]
```

## External Dependencies
- `orders.OrderRepository` — controller-level injection (data-import.controller.ts:34).
- `orders.SalesOrder`, `orders.GovDocsSku` entities — TypeOrmModule.forFeature (module:15).
- `orders.ZapierWebhookService` — sku-import.service.ts:6.
- `skus.SkuPricingService` — sku-import.service.ts:7.
- `shared.CsvProcessorService` — used by every CSV endpoint.

## Confidence & Gaps
- HIGH that CSV parsing is centralized; data-imports does NOT duplicate the parser.
- forwardRef into OrdersModule/SkusModule indicates entity-level coupling that may signal misplaced ownership.
- Shipping CSV use-cases (UPS/FedEx/IMB billing) also use `csv-parse` — possibly through the same wrapper; should be verified in Phase 2 cross-cut.
