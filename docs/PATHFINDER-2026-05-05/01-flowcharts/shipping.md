# shipping — Flowchart

## Sources
- `apps/api/src/shipping/shipping.module.ts:1-77`
- `apps/api/src/shipping/shipping-core.module.ts:1-43`
- `apps/api/src/shipping/infrastructure/http/v1/shipments.controller.ts:1-474`
- `apps/api/src/shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts:1-270`
- `apps/api/src/shipping/application/use-cases/process-imb-tracking-csv.use-case.ts:1-199`
- `apps/api/src/shipping/application/use-cases/process-ups-billing-csv.use-case.ts:1-197`
- `apps/api/src/shipping/application/use-cases/process-tracking-csv.use-case.ts:1-100`
- `apps/api/src/shipping/domain/entities/shipment.entity.ts:1-133`
- `apps/api/src/shipping/domain/services/shipment-creator.service.ts:1-199`
- `apps/api/src/shipping/domain/services/usps-weight-check.service.ts:1-165`
- `apps/api/src/orders/orders.module.ts:23,100`
- `apps/api/src/orders/domain/services/shipment-creator.service.ts:1-217`
- `apps/api/src/orders/application/use-cases/mark-sales-order-as-shipped.use-case.ts:1-110`
- `apps/api/src/siteflow/infrastructure/queues/webhook.processor.ts:85-189`

## Key Findings

**Primary path (webhook → shipment):**
1. `WebhookProcessor` (siteflow webhook.processor.ts:85) routes `shipment.shipped` to `HandleShipmentShippedWebhookUseCase.execute` (handle-shipment-shipped-webhook.use-case.ts:23).
2. Loads SalesOrder by `sourceShipmentId` (:42), applies carrier-specific logic (USPS MM → Ground Advantage; UPS Ground detection) (:46-71), updates SalesOrder status/tracking/cost (:82), then upserts a Shipment with carrier, costs, address (:100-188).
3. PACE shipment hook at :140 / :198 is **commented out** — label propagation to PACE is currently disabled.

**Critical duplication:** Two `ShipmentCreatorService` exist:
- `apps/api/src/shipping/domain/services/shipment-creator.service.ts` — exported via `shipping-core.module.ts:31`.
- `apps/api/src/orders/domain/services/shipment-creator.service.ts` — provided in `orders.module.ts:100`, consumed by `MarkSalesOrderAsShippedUseCase` at mark-sales-order-as-shipped.use-case.ts:92.

**CSV ingest paths:**
- `POST /shipments/upload-ups-billing` → `ProcessUpsBillingCsvUseCase` (creates Shipments, source=`SHIPPING_API`).
- `POST /shipments/upload-imb-tracking` → `ProcessImbTrackingCsvUseCase` (raw SQL CASE WHEN bulk update; no Shipment row created).
- `POST /shipments/upload-tracking` → `ProcessTrackingCsvUseCase` (raw SQL CASE WHEN bulk update).
- FedEx symmetric to UPS (file referenced; not read).

**Weight check:** `UspsWeightCheckService.checkAndUpdateUspsOrders` (usps-weight-check.service.ts:38) — 13oz USPS-MM cap; auto-downgrade to Ground Advantage with audit via `ShippingAuditService.logShippingMethodChange`.

## Mermaid

```mermaid
flowchart TD
  A["SiteFlow webhook shipment.shipped<br/>siteflow/.../webhook.processor.ts:85"] --> B["HandleShipmentShippedWebhookUseCase.execute<br/>handle-shipment-shipped-webhook.use-case.ts:23"]
  B --> C["Load SalesOrder<br/>:42"]
  C --> D["Carrier logic (USPS MM→GA, UPS detect)<br/>:46"]
  D --> E["Update SalesOrder status/tracking/costs<br/>:82"]
  E --> F{Shipment exists?}
  F -->|yes| G["Update Shipment<br/>:100"]
  F -->|no| H["Create Shipment<br/>:143"]
  G --> I[("DB shipments<br/>shipment.entity.ts")]
  H --> I
  I -.disabled.-> J["createPaceShipment<br/>:198 COMMENTED"]:::dead

  K["POST /shipments/upload-ups-billing<br/>shipments.controller.ts:272"] --> L["ProcessUpsBillingCsvUseCase<br/>process-ups-billing-csv.use-case.ts:33"] --> I
  M["POST /shipments/upload-imb-tracking<br/>shipments.controller.ts:323"] --> N["ProcessImbTrackingCsvUseCase<br/>process-imb-tracking-csv.use-case.ts:69"] --> O[("DB sales_orders.tracking_number<br/>raw SQL CASE")]
  P["POST /shipments/upload-tracking<br/>shipments.controller.ts:341"] --> Q["ProcessTrackingCsvUseCase<br/>process-tracking-csv.use-case.ts:22"] --> O

  R["MarkSalesOrderAsShippedUseCase<br/>orders/.../mark-sales-order-as-shipped.use-case.ts:25"] --> S["orders.ShipmentCreatorService.createShipmentRecord<br/>orders/domain/services/shipment-creator.service.ts (DUPLICATE)"]
  S --> I

  T["UspsWeightCheckService.checkAndUpdateUspsOrders<br/>usps-weight-check.service.ts:38"] --> U["ShippingAuditService.logShippingMethodChange<br/>:102"]

  classDef dead fill:#444,color:#fff,stroke-dasharray:5 5
```

## External Dependencies
- `siteflow.WebhookProcessor` is the entry — webhook.processor.ts:85 routes inbound `shipment.shipped`.
- `orders.SalesOrder` entity — read/write throughout.
- `orders.ShipmentCreatorService` — duplicated; consumed at orders/.../mark-sales-order-as-shipped.use-case.ts:92.
- `pace.PaceOrderPort.createJobShipment` — referenced but commented in handle-shipment-shipped-webhook.use-case.ts:140.
- `shared.CarrierMappingService`, `shared.CsvProcessorService`.

## Confidence & Gaps
- HIGH on webhook path and ShipmentCreator duplication evidence.
- FedEx CSV processor file not read (assumed symmetric to UPS).
- Carrier label-generation outbound calls (UPS/FedEx/USPS rate APIs) not located in `shipping/`; may live elsewhere.
