# Product Requirements Document (PRD)

## Feature: Separate Workflow for Update Orders

### Objective
Improve the reliability, traceability, and automation of processing Update Program orders by saving entire Update order files to a dedicated database table (`update_orders`) and enabling a clean handoff from Billy's processing workflow to the main Daily/Large order pipeline via an API.

---

## Background

Update orders differ from Daily/Large orders in the following ways:
- They are processed monthly and involve marketing mail eligibility checks and machine inserting decisions.
- Billy, the other developer, processes the initial order file, groups orders into “versions,” runs CASS verification on eligible USPS MM orders, and generates shipping labels.
- He currently drops two CSVs (One specifically for Siteflow and one for CASS rejects) into a shared directory, and these are manually combined and cross-referenced against the original order then submitted to the normal flow by another developer.
- This manual step is cumbersome and has led to costly errors.

---

## Proposal

### Summary

1. Ingest and persist the full Update order file into a dedicated table: `update_orders`.
2. Continue using the `order_lines` table for SKU-level item data tied to each update order.
3. Provide an endpoint for Billy to submit a list of Sales Order Numbers to release into the normal flow.
4. Automate error checking and improve traceability of order selection and state.

---

## Functional Requirements

### 1. Database Table: `update_orders`

| Field Name                 | Type      | Description                                                |
| -------------------------- | --------- | ---------------------------------------------------------- |
| id                         | UUID / PK | Unique identifier                                          |
| sales_order_number         | String    | The Sales Order Number                                     |
| job_number                 | String    | Reference to the related job                               |
| source_order_id            | String    | External system reference (optional)                       |
| status                     | String    | Processing status (e.g., `pending`, `released`)            |
| created_date               | Timestamp | Timestamp when record was created                          |
| updated_date               | Timestamp | Timestamp when record was updated                          |
| ship_via                   | String    | Shipping method                                            |
| shipping_addressee         | String    | Name of recipient                                          |
| shipping_attention         | String    | Optional attention line                                    |
| shipping_address_1         | String    | Primary address line                                       |
| shipping_address_2         | String    | Secondary address line                                     |
| shipping_city              | String    | City                                                       |
| shipping_state_province    | String    | State or Province                                          |
| shipping_zip               | String    | Postal code                                                |
| shipping_country           | String    | Country                                                    |
| shipping_phone             | String    | Phone number                                               |
| transaction_name           | String    | GovDocs internal reference                                 |
| third_party_account_number | String    | Optional billing info                                      |
| "packageLabelId"           | String    | SKU for branded label                                      |
| poster_check_enabled       | String    | Yes/No                                                     |
| tracking_number            | String    | Carrier tracking number or IMB                             |
| poster_check_code          | String    | QR code for verification                                   |
| custom_form                | String    | One of: Update, Daily, Large                               |
| is_test                    | Boolean   | Marks test orders (default: false)                         |
| weight                     | Numeric   | Weight of package                                          |
| transaction_id             | String    | Return info from SiteFlow or carrier                       |
| insert_method              | Enum      | Insertion method (e.g., Hand Pack, Machine Inserted)       |
| version                    | String    | Grouping logic applied by Billy                            |
| cass_verified              | Boolean   | Whether address passed USPS CASS check                     |
| shipping_label_ready       | Boolean   | Whether shipping label was created                         |
| is_selected                | Boolean   | Whether this order was chosen to flow into normal pipeline |
| selected_by                | String    | Name or system that selected it                            |
| selected_at                | Timestamp | Selection timestamp                                        |

---

### 2. Shared Table: `order_lines`

- No changes needed. Continue using the existing `order_lines` table.
- Each `order_lines.sales_order_number` will match either:
  - a `sales_orders.sales_order_number` (for Daily/Large), or
  - an `update_orders.sales_order_number` (for Updates)

---

### 3. API Endpoint

**POST /api/orders/updates/release**

Accepts a payload:
```json
{
  "sales_order_numbers": ["123456", "123457", "123458"],
  "selected_by": "order_version | cass_reject"
}
```

**Behavior:**
- Validate sales order numbers exist in `update_orders`
- Mark records as `is_selected = true`, populate `selected_by` and `selected_at`
- Queue the selected records for processing in the normal flow (just like Daily/Large)

---

## Optional Enhancements

- Lightweight UI to view `update_orders`, apply filters, and trigger selection
- Slack or Email notification for errors in file ingestion or selection
- Dry-run endpoint to preview which orders will go to the main flow

---

## Benefits

- Eliminates manual CSV lookups and submission
- Reduces errors in high-stakes SLA orders
- Creates a traceable, auditable workflow
- Enables automation and future scalability

---

## Owner
Patrick Hoydar

## Stakeholders
- Billy (Developer, Initial Update File Processing)
- GovDocs (Client)
- Production/Shipping Team