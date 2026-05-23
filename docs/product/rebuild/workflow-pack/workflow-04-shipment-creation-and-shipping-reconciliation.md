# Workflow 04: Shipment Creation and Shipping Reconciliation

## Business Purpose

Capture shipped-order information, update local order/shipment state, and reconcile shipping-related financial data so fulfillment and reporting remain accurate.

## Trigger

- inbound shipment shipped webhooks from SiteFlow
- manual mark-as-shipped actions
- reconciliation use cases that update shipping costs from shipment records

## Start State

- A sales order exists
- Production or shipping systems emit shipment-related data, or a manual shipment action occurs

## End State

- sales order reflects shipped state and tracking information
- shipment record exists or is updated
- shipping cost fields are populated consistently enough for reporting and invoice processes

## Happy Path

1. Shipment event arrives with source shipment ID, tracking, carrier, cost, and address data.
2. The app resolves the local sales order by sales order number.
3. Sales order shipping fields and status are updated.
4. An existing shipment row is updated or a new one is created.
5. Carrier and cost details are stored for later reconciliation and reporting.
6. Additional reconciliation use cases can backfill or normalize shipping costs onto sales orders.

## Exception Paths

- webhook arrives for an unknown sales order
- duplicate shipment events update the same order multiple times
- ship-via normalization changes the local order unexpectedly
- published cost, negotiated cost, and incentives disagree
- manual shipping action conflicts with webhook-driven updates
- downstream PACE shipment creation is needed but missing or disabled

## Systems Involved

- shipment webhook controller and queue
- `HandleShipmentShippedWebhookUseCase`
- `MarkSalesOrderAsShippedUseCase`
- shipment repository
- sales order repository
- carrier mapping service
- PACE shipment mapping service
- shipping cost reconciliation use cases and reports

## Data and Source of Truth

| Entity | Created By | Source of Truth |
|--------|------------|-----------------|
| Shipment event data | External system | External input, mirrored locally |
| Shipment record | App from external/manual inputs | App database |
| Tracking number and ship date | Webhook/manual flow | App database |
| Shipping costs | Webhook + reconciliation logic | App database using external input |
| Ship-via classification | App normalization logic | App database, but driven by external carrier data |

## Known Business Rules

- test shipments are ignored
- certain carrier-service combinations rewrite the local `shipVia`
- if the sales order is not already posted, shipment handling sets status to `SHIPPED`
- negotiated cost can override published cost for net calculations
- shipment reconciliation later writes cost details back to sales orders

## Manual Intervention Points

- fixing shipments that cannot be matched to a sales order
- correcting ship-via values after carrier normalization
- resolving duplicated or conflicting shipment data
- auditing incorrect shipping costs or adjustments

## Current Pain Points

- This workflow mixes order status updates, shipment persistence, carrier normalization, and financial reconciliation.
- Cost logic is spread between webhook handling and later reconciliation.
- The audited null-check bug in webhook handling shows the workflow is fragile around missing data.
- There is no clearly defined authority when manual updates conflict with external shipment events.

## Rebuild Goals

- Treat shipment ingestion as an idempotent event-processing workflow.
- Separate shipment-state capture from financial reconciliation.
- Define explicit precedence rules between external events, local overrides, and manual corrections.
- Provide operator tools for replay, correction, and audit.

## Parity Criteria

- Shipped orders still receive correct tracking, status, and ship date updates.
- Shipment records are not duplicated during retries or replays.
- Shipping cost fields remain accurate for downstream reporting and finance.
- Manual shipment operations remain possible where the business still needs them.

## Open Questions

- Which system is authoritative for final shipping cost?
- When are manual ship-via corrections acceptable?
- Is PACE shipment creation still required for every shipment?
- Which downstream reports depend on today’s shipment and sales-order cost fields?
