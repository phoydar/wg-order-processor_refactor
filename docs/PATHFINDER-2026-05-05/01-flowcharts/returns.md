# returns — Flowchart

## Sources
- `apps/api/src/returns/returns.module.ts:1-52`
- `apps/api/src/returns/infrastructure/http/v1/returns.controller.ts:1-166`
- `apps/api/src/returns/application/services/returns-cron.service.ts:1-147`
- `apps/api/src/returns/application/services/weekly-returns-report.service.ts:1-310`
- `apps/api/src/returns/application/use-cases/create-return.use-case.ts:1-75`
- `apps/api/src/returns/application/use-cases/get-returns.use-case.ts:1-33`
- `apps/api/src/returns/application/use-cases/get-sales-order-for-return.use-case.ts:1-67`
- `apps/api/src/returns/domain/services/sales-order-normalizer.service.ts:1-63`
- `apps/api/src/returns/domain/services/return-reasons.service.ts:1-92`
- `apps/api/src/returns/domain/entities/return.entity.ts:1-93`
- `apps/api/src/returns/infrastructure/persistence/typeorm-returns.repository.ts:1-62`
- `apps/api/src/notifications/domain/services/notification.service.ts:1-42`

## Key Findings

**HTTP endpoints:** create return, list, reasons, sales-order lookup, weekly report (manual trigger), pending/failed reports, retry-failed.

**Create-return path:** `CreateReturnUseCase.execute` (create-return.use-case.ts:23) → `ReturnReasonsService.validateReason` → `findOrCreateReason` → `trackUsage` → `SalesOrderNormalizerService.normalizeSalesOrderNumber` (sales-order-normalizer.service.ts:14) — extracts 8-digit number from formats like `GD.01062817.2`, `1062817` → `Return.create` saved via `TypeormReturnsRepository.save`.

**Cron:** `@EnvironmentCron` (returns-cron.service.ts:36-41) — every Wednesday 17:00 America/New_York; production-only, gated by `ENABLE_RETURNS_REPORT_CRON`. Calls `WeeklyReturnsReportService.generateAndSendWeeklyReport` (weekly-returns-report.service.ts:50).

**Weekly report:**
- Loads PENDING returns (date-range default = previous week).
- Generates CSV string in memory (`generateCsvData` :208).
- POSTs to Zapier (`umrf9nv`) with exponential-backoff retry x3 (1s/2s/4s) (`sendToZapierWithRetry` :231).
- On success → mark REPORTED + ActivityLog. On failure → mark FAILED + ActivityLog.
- Cron service additionally pings two Zapier webhooks via `NotificationService` (status `ubbc103`, error `2d25wte`).

**No S3 writes.** Returns module is fully Zapier-driven.

## Mermaid

```mermaid
flowchart TD
  A["POST /api/v1/returns<br/>returns.controller.ts:37"] --> B["CreateReturnUseCase<br/>create-return.use-case.ts:23"]
  B --> C["ReturnReasonsService.validateReason/findOrCreateReason/trackUsage<br/>return-reasons.service.ts:30,43,56"]
  B --> D["SalesOrderNormalizerService.normalize<br/>sales-order-normalizer.service.ts:14"]
  D --> E["Query orders.SalesOrder<br/>typeorm-returns.repository.ts:41"]
  B --> F[("DB returns (PENDING)<br/>typeorm-returns.repository.ts:14")]

  G["GET /api/v1/returns<br/>returns.controller.ts:48"] --> H["GetReturnsUseCase<br/>get-returns.use-case.ts:19"]
  I["GET /api/v1/returns/reasons<br/>:64"] --> J["GetReturnReasonsUseCase<br/>get-return-reasons.use-case.ts:8"]
  K["GET /api/v1/returns/sales-order/:n<br/>:69"] --> L["GetSalesOrderForReturnUseCase<br/>get-sales-order-for-return.use-case.ts:33"]

  M["@EnvironmentCron Wed 17:00 ET<br/>returns-cron.service.ts:36"] --> N["ReturnsCronService.handleWeeklyReturnsReport<br/>:42"]
  N --> O["WeeklyReturnsReportService.generateAndSendWeeklyReport<br/>weekly-returns-report.service.ts:50"]
  O --> P["Query PENDING returns<br/>:63"]
  P --> Q["generateCsvData<br/>:208"]
  Q --> R["POST Zapier umrf9nv (retry x3)<br/>:231"]
  R --> S{success?}
  S -->|yes| T[("Mark REPORTED<br/>:115")]
  S -->|no| U[("Mark FAILED<br/>:149")]
  N --> V["NotificationService.sendStatusNotification<br/>notification.service.ts:29"]
  N --> W["NotificationService.sendErrorNotification<br/>notification.service.ts:11"]

  X["POST /reports/weekly<br/>:74"] --> Y["ReturnsCronService.triggerWeeklyReport<br/>:87"] --> O
  Z["POST /reports/retry-failed<br/>:153"] --> AA["retryFailedReturns<br/>:123"] --> AB["Reset failed→pending"] --> O
```

## External Dependencies
- `orders.SalesOrder` (read) — returns.module.ts:6, typeorm-returns.repository.ts:41
- `notifications.NotificationService` — returns.module.ts:22
- `shared.ActivityLogService` — weekly-returns-report.service.ts:9
- External Zapier webhooks: `umrf9nv` (report), `ubbc103` (status), `2d25wte` (error)

## Confidence & Gaps
- HIGH on cron + report path.
- No postback / S3 integration (clean boundary).
- ActivityLogService destination not verified.
