# orders — Flowchart

## Sources
- `apps/api/src/orders/infrastructure/http/v1/orders.controller.ts:49-193`
- `apps/api/src/orders/application/use-cases/process-order-file.use-case.ts:28-109`
- `apps/api/src/orders/application/use-cases/validate-order-file.use-case.ts:21-54`
- `apps/api/src/orders/application/use-cases/process-validated-order.use-case.ts:30-72`
- `apps/api/src/orders/domain/services/order.service.ts:46-99`
- `apps/api/src/orders/domain/factories/order.factory.ts:21-403`
- `apps/api/src/orders/infrastructure/persistence/typeorm-order.repository.ts:32-100`
- `apps/api/src/orders/application/handlers/order-file-processed.handler.ts:34-98`
- `apps/api/src/orders/infrastructure/http/v1/sales-orders.controller.ts:38-80`
- `apps/api/src/orders/orders.module.ts:60-117`

## Key Findings

**Primary path (CSV bulk ingest):**
- `OrdersController.uploadOrderFile` → `ProcessOrderFileUseCase.execute` (process-order-file.use-case.ts:28)
- `CsvProcessorService.processFile` (shared) → `ValidateOrderFileUseCase.execute` (validate-order-file.use-case.ts:21)
- `OrderValidationService.validateOrderFile` (orders/domain) — validates schema, SKUs, addresses, ship methods
- `ProcessValidatedOrderUseCase.execute` → `OrderService.processValidatedOrder` (order.service.ts:46) — wraps in UnitOfWork transaction
- `OrderFactory.createOrderAggregate` (order.factory.ts:21) — pre-caches SKUs for O(1) lookup; builds Job + OrderHeader + SalesOrders + OrderLines
- `TypeOrmOrderRepository.saveOrderAggregate` — bulk-saves in 2000-row batches
- Emits **`order.file.processed`** → `OrderFileProcessedHandler.handleOrderFileProcessed` (handler:34)
  - `JobSummaryService.generateJobSummary` (jobs feature)
  - `UspsWeightCheckService.checkAndUpdateUspsOrders` (shipping feature) — may downgrade USPS-MM → Ground Advantage in-memory
  - `UspsWeightChangeReportService.generateReport` → S3 audit CSV
  - `CreateSiteflowOrderUseCase.execute` (siteflow feature) — handler:91

**Secondary endpoints:** `POST /orders/validate`, `POST /orders/versions`, `GET /orders`, `GET /orders/:orderNumber/details`, `GET /orders/:jobNumber/metadata`, `PUT /sales-orders/:salesOrderNumber/tracking`, `PUT /sales-orders/:salesOrderNumber/ship-via`.

## Mermaid

```mermaid
flowchart TD
  A["POST /orders<br/>orders.controller.ts:49"] --> B["ProcessOrderFileUseCase.execute<br/>process-order-file.use-case.ts:28"]
  B --> C["CsvProcessorService.processFile<br/>shared/services/csv-processor.service"]
  C --> D["ValidateOrderFileUseCase.execute<br/>validate-order-file.use-case.ts:21"]
  D --> E["OrderValidationService.validateOrderFile<br/>orders/domain/services/order-validation.service"]
  E --> F{isValid?}
  F -->|no| G["BadRequestException"]
  F -->|yes| H["ProcessValidatedOrderUseCase.execute<br/>process-validated-order.use-case.ts:30"]
  H --> I["OrderService.processValidatedOrder<br/>order.service.ts:46"]
  I --> J["OrderFactory.createOrderAggregate<br/>order.factory.ts:21"]
  J --> N["TypeOrmOrderRepository.saveOrderAggregate<br/>typeorm-order.repository.ts:32"]
  N --> O[("DB: Job, OrderHeader,<br/>SalesOrder, OrderLine")]
  O --> P["emit order.file.processed<br/>process-validated-order.use-case.ts:60"]
  P --> Q["OrderFileProcessedHandler.handleOrderFileProcessed<br/>order-file-processed.handler.ts:34"]
  Q --> R["JobSummaryService.generateJobSummary<br/>jobs/domain/services/job-summary.service"]
  Q --> S["UspsWeightCheckService.checkAndUpdateUspsOrders<br/>shipping/domain/services/usps-weight-check.service"]
  S --> T["UspsWeightChangeReportService.generateReport<br/>shipping/domain/services/usps-weight-change-report.service"]
  T --> U[("S3: weight change audit CSV")]
  S --> V["CreateSiteflowOrderUseCase.execute<br/>siteflow/.../create-siteflow-order.use-case.ts:49"]
  V --> W[("SiteFlow ERP")]
  R --> X[/"Terminal: job ready for production"/]

  Y["POST /orders/validate<br/>orders.controller.ts:102"] --> D
  Z["POST /orders/versions<br/>orders.controller.ts:172"] --> AA["ProcessOrderVersionsUseCase.execute"]
  AB["GET /orders<br/>orders.controller.ts:122"] --> AC["GetOrdersUseCase.execute"]
  AD["GET /orders/:orderNumber/details<br/>orders.controller.ts:166"] --> AE["GetOrderDetailsUseCase.execute"]
  AF["PUT /sales-orders/:n/tracking<br/>sales-orders.controller.ts:57"] --> AG[("DB update")]
```

## External Dependencies (cross-feature call sites)
- `siteflow.CreateSiteflowOrderUseCase.execute` — called at `order-file-processed.handler.ts:91`
- `jobs.JobSummaryService.generateJobSummary` — called at `order-file-processed.handler.ts:45`
- `shipping.UspsWeightCheckService.checkAndUpdateUspsOrders` — called at `order-file-processed.handler.ts:72`
- `shipping.UspsWeightChangeReportService.generateReport` — called at `order-file-processed.handler.ts:76`
- `jobs.JobNumberService` — called at `process-order-file.use-case.ts:84`
- `postback.PostbackFileService` — referenced in validation success path

## Confidence & Gaps
- HIGH on the CSV happy path; every node tied to a real line.
- Postback fan-out from `order.validation.success` event not traced beyond emission.
- SiteFlow internals stopped at the boundary (covered by siteflow flowchart).
