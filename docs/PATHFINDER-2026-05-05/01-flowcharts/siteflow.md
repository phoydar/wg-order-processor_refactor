# siteflow — Flowchart

## Sources
- `apps/api/src/siteflow/siteflow.module.ts:1-55`
- `apps/api/src/siteflow/infrastructure/http/v1/siteflow-webhook.controller.ts:1-172`
- `apps/api/src/siteflow/infrastructure/queues/webhook.service.ts:1-34`
- `apps/api/src/siteflow/infrastructure/queues/webhook.processor.ts:1-213`
- `apps/api/src/siteflow/application/use-cases/handle-siteflow-webhook.use-case.ts:1-142`
- `apps/api/src/siteflow/application/use-cases/create-siteflow-order.use-case.ts:1-876`
- `apps/api/src/siteflow/application/use-cases/resubmit-siteflow-orders.use-case.ts:1-95`
- `apps/api/src/siteflow/application/services/print-ready-polling.service.ts:1-226`
- `apps/api/src/siteflow/infrastructure/http/v1/siteflow-api.controller.ts:1-792`

## Key Findings

**Outbound (order → SiteFlow):**
- `CreateSiteflowOrderUseCase.execute` (create-siteflow-order.use-case.ts:49) orchestrates: `sortOrdersBySla` (:79) → `sortOrdersByShipVia` (:87) → `assignWallNumbers` (:118 — DB write) → `createAndValidateOrders` (:143 — persists `SiteflowOrder` entity, status PENDING_VALIDATION → VALIDATED) → `submitOrders` (:332 — adapter call with retry) → emit `siteflow.orders.submitted` (:375).

**Inbound (SiteFlow → API):**
- `SiteflowWebhookController` (siteflow-webhook.controller.ts) exposes 14 webhook endpoints: `order.*`, `shipment.*`, `component.printed`, `stock.alert`, `sub-batch.*`.
- Each enqueues to Bull `siteflow-webhooks` via `WebhookService.queueWebhook` (webhook.service.ts:14) — 3 retries.
- `WebhookProcessor` (webhook.processor.ts) routes by event type:
  - Order status events → `HandleSiteflowWebhookUseCase.handleOrderStatusUpdated` (handle-siteflow-webhook.use-case.ts:54) — updates `SiteflowOrder.status`, captures `SiteflowWebhookEvent`, emits `order.status.printready` when matched.
  - `shipment.shipped` → `HandleShipmentShippedWebhookUseCase` (cross-feature: shipping).
  - Sub-batch events → partially implemented (TODO stubs).
  - Other events → `captureWebhookEvent` (handle-siteflow-webhook.use-case.ts:41) for raw logging.

**Print-ready polling:**
- `PrintReadyPollingService.handleSiteflowOrdersSubmitted` (print-ready-polling.service.ts:41) listens to `siteflow.orders.submitted` and starts a 2-minute poll loop.
- When all orders print-ready: `handleJobPrintReady` (:140) → adapter `getOpenBuckets` (:153) → `BucketSortingService.sortBuckets` (:158, persists `SiteflowBucket`) → loop `createBatchFromBucket` (:176) → `sendZapierWebhook` (:204).

**Resubmission:** `ResubmitSiteflowOrdersUseCase` (resubmit-siteflow-orders.use-case.ts:18) finds PENDING orders by jobNumber and resubmits.

## Mermaid

```mermaid
flowchart TD
  subgraph Outbound["Outbound"]
    O1["CreateSiteflowOrderUseCase.execute<br/>create-siteflow-order.use-case.ts:49"] --> O2["sortOrdersBySla<br/>:79"]
    O2 --> O3["sortOrdersByShipVia<br/>:87"]
    O3 --> O4["assignWallNumbers (DB)<br/>:118"]
    O4 --> O5["createAndValidateOrders<br/>:143 (DB SiteflowOrder)"]
    O5 --> O6["submitOrders + retry<br/>:332"]
    O6 --> O7["emit siteflow.orders.submitted<br/>:375"]
  end

  subgraph Inbound["Inbound webhooks"]
    W1["SiteflowWebhookController<br/>siteflow-webhook.controller.ts (14 routes)"] --> W2["WebhookService.queueWebhook<br/>webhook.service.ts:14"]
    W2 --> W3["WebhookProcessor<br/>webhook.processor.ts"]
    W3 -->|order.status.*| W4["HandleSiteflowWebhookUseCase.handleOrderStatusUpdated<br/>handle-siteflow-webhook.use-case.ts:54"]
    W3 -->|shipment.shipped| W5["HandleShipmentShippedWebhookUseCase<br/>cross-feature: shipping"]
    W3 -->|sub-batch.*| W6["handleSubBatchScanned<br/>handle-siteflow-webhook.use-case.ts:103"]
    W3 -->|other| W7["captureWebhookEvent<br/>handle-siteflow-webhook.use-case.ts:41"]
    W4 --> W8["emit order.status.printready<br/>:93"]
  end

  subgraph Polling["Print-ready polling"]
    P1["PrintReadyPollingService.handleSiteflowOrdersSubmitted<br/>print-ready-polling.service.ts:41"] --> P2["startPolling 2 min<br/>:56"]
    P2 --> P3["checkPrintReadyStatus<br/>:98"]
    P3 -->|all ready| P4["handleJobPrintReady<br/>:140"]
    P4 --> P5["adapter.getOpenBuckets<br/>:153"]
    P5 --> P6["BucketSortingService.sortBuckets<br/>:158 (DB)"]
    P6 --> P7["adapter.createBatchFromBucket loop<br/>:176"]
    P7 --> P8["sendZapierWebhook<br/>:204"]
  end

  O7 -.event.-> P1
  W8 -.event.-> P3

  R1["POST /siteflow-adapter/v1/orders/resubmit<br/>siteflow-api.controller.ts:427"] --> R2["ResubmitSiteflowOrdersUseCase<br/>resubmit-siteflow-orders.use-case.ts:18"]
```

## External Dependencies
- `shipping.HandleShipmentShippedWebhookUseCase` — webhook.processor.ts:187
- `pace.PaceOrderPort.createJobPart/updateJobStatus` — siteflow-api.controller.ts:246, ~260
- `shared.S3Service.getPreSignedUrl` — create-siteflow-order.use-case.ts:390
- `orders.PosterCheckService.generatePosterCheckCode` — create-siteflow-order.use-case.ts:601
- `SITEFLOW_API_ADAPTER` (ErpOrderPort) — submitOrder, validateOrder, getOpenBuckets, createBatchFromBucket
- External: Zapier webhook — print-ready-polling.service.ts:206

## Confidence & Gaps
- HIGH on outbound, webhook ingest, print-ready polling.
- Sub-batch handlers are TODO stubs.
- `BucketSortingService.sortBuckets` algorithm not read.
