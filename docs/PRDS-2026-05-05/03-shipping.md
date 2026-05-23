# PRD 03 — Shipping & Fulfillment

**Parent:** [00-master.md](00-master.md)
**Module:** `shipping`

## 1. Problem

Each printed order ships via a carrier (UPS, FedEx, USPS) with a unique tracking number, weight, and per-package cost. We must:
- Receive shipped notifications from SiteFlow webhooks and create canonical `Shipment` records.
- Ingest carrier billing CSVs for cost reconciliation.
- Ingest IMB (Intelligent Mail Barcode) tracking for USPS shipments.
- Perform pre-ship sanity checks (e.g., USPS Marketing Mail 13 oz cap → auto-downgrade to Ground Advantage).
- Provide an authoritative shipping audit trail for finance and compliance.

## 2. Users & primary workflows

- **Production Operator** scans/labels in SiteFlow; we receive the `shipment.shipped` webhook and persist.
- **Ops Coordinator** uploads carrier billing CSVs (UPS, FedEx) for cost reconciliation.
- **Ops Coordinator** uploads IMB tracking CSVs for USPS jobs.
- **Ops Coordinator** can manually mark a sales order shipped when needed.

## 3. Goals

1. One canonical `Shipment` record per tracking number.
2. One `ShipmentCreatorService` (single home, no duplicates) used by all paths that create shipments.
3. USPS-MM weight checks performed pre-ship and audited.
4. Cost reconciliation via carrier billing CSV ingest.
5. Idempotent webhook ingest (replays are safe).

## 4. Non-goals

- Generating shipping labels in V1 (SiteFlow handles label generation).
- Real-time rate shopping.
- Direct API integration with carrier APIs for label printing in V1.

## 5. Functional requirements

### 5.1 Endpoints

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/shipments` | Paginated list with filters. |
| `GET` | `/shipments/:trackingNumber` | Detail view. |
| `POST` | `/shipments/upload-ups-billing` | UPS billing CSV ingest. |
| `POST` | `/shipments/upload-fedex-billing` | FedEx billing CSV ingest. |
| `POST` | `/shipments/upload-imb-tracking` | USPS IMB tracking CSV ingest (no Shipment row created — only tracking populated on SalesOrder). |
| `POST` | `/shipments/upload-tracking` | Generic CSV: SalesOrder + tracking. |
| `POST` | `/sales-orders/:n/mark-shipped` | Manual single-order mark-shipped. |

### 5.2 Webhook-driven shipment creation

`HandleShipmentShippedWebhookUseCase` (triggered from `siteflow.WebhookProcessor` for `shipment.shipped`):
1. Load `SalesOrder` by `sourceShipmentId`.
2. Apply carrier-specific normalization (USPS-MM detection, UPS Ground recognition).
3. Update `SalesOrder` status, tracking, cost fields.
4. Upsert `Shipment` (unique on tracking number) using the canonical `ShipmentCreatorService`.
5. Emit typed `ShipmentStatusChangedEvent`.
6. Write `ActivityLog` entry.

Idempotency: keyed on `tracking_number`. A second event for the same tracking number reconciles fields but doesn't create duplicates.

### 5.3 USPS-MM weight check

`UspsWeightCheckService` runs against newly persisted orders (listener on `order.file.processed`):
- For ship-via = USPS Marketing Mail, compute total weight from SKU weights × quantities.
- If > 13 oz, auto-downgrade to USPS Ground Advantage in the SalesOrder.
- Write a CSV audit report to S3 listing every change with prior/new method.
- Emit `ActivityLog` entry per change.

### 5.4 CSV ingestion paths

All four CSV endpoints:
- Stream-parse via shared `CsvProcessorService`.
- Validate via `CsvValidationService` with per-endpoint schema.
- Bulk-update via shared `BulkUpdateHelper` (CASE WHEN or VALUES depending on volume).
- Return per-file response with success counts and a per-row error list.
- Activity-log the import job start/complete/fail.

### 5.5 Shipment creator (single, authoritative)

`ShipmentCreatorService.createShipmentRecord(data, source: ShipmentSource)`:
- Source enum: `WEBHOOK`, `MANUAL`, `BILLING_CSV`, `IMB_CSV`, `TRACKING_CSV`.
- Extracts job number, address, carrier code/service/alias, costs (published + negotiated), wall data.
- Maps carrier-service strings via `mapCarrierService` helper.
- Persists or updates the `Shipment` row by `tracking_number`.

## 6. Domain model

| Entity | Notes |
|---|---|
| `Shipment` | trackingNumber UNIQUE, salesOrderNumber, jobNumber, carrierCode, carrierService, carrierAlias, publishedCost, negotiatedCost, weight, addressTo (JSONB), source (enum), sourceData (JSONB), createdAt. |
| `ShipmentSource` (enum) | WEBHOOK / MANUAL / BILLING_CSV / IMB_CSV / TRACKING_CSV. |
| `ShippingMethodChange` | audit row when USPS auto-downgrade fires. |

## 7. Cross-feature contracts

- Listens: `siteflow.WebhookProcessor` `shipment.shipped` events; `order.file.processed` (for weight check).
- Emits: `ShipmentStatusChangedEvent`.
- Reads: `SalesOrder`, SKU weights from catalog (PRD 06).

## 8. Non-functional requirements

- Webhook → DB write at p95 < 1s.
- Billing CSV ingest of 50k rows < 60s.
- All bulk updates batched (default 500 for CASE WHEN; 2000 for VALUES).
- All cost values stored as integer cents (no floats).

## 9. Acceptance criteria

- Two `shipment.shipped` webhooks for the same tracking number produce one `Shipment` row.
- Uploading the same UPS billing CSV twice produces idempotent results (cost values updated, no duplicate shipments).
- A USPS-MM order at 14 oz is auto-downgraded and audited; the next downstream step sees Ground Advantage.
- Tracking-only CSVs (IMB / generic) update `SalesOrder.tracking_number` but never create `Shipment` rows.

## 10. Open questions

- Do we eventually want PACE-side shipment creation (the legacy code's `createPaceShipment` was disabled)? If yes, who owns reconciliation?
- Should weight check live in `shipping` or be re-homed to `orders` to keep the failure visible at validation time?
