# Database Design Baseline

## Status

Accepted baseline for the rebuild planning phase.

Date: 2026-05-23

## Purpose

This document defines the first database design rules for the order processor rebuild.
It uses the current production schema as vocabulary and risk evidence, not as a
table-for-table migration plan.

Source inputs:

- `docs/audits/orders-db-schema-dump.sql`
- `docs/audits/orders-db-current-live-schema.csv`
- `docs/audits/column-inventory.csv`
- `docs/audits/row-counts.csv`
- current rebuild workflow pack

The goal is to make persistence boring, explicit, and easy to reason about before
we implement canonical jobs, sales orders, order lines, SiteFlow handoff, or
Update order routing.

## Summary Decision

Use a modular PostgreSQL design with coarse schemas, app-owned internal IDs,
business identifiers as unique indexed attributes, and foreign keys only where
the application owns both sides of the relationship.

Do not recreate the legacy schema table-for-table.

The rebuild should preserve production vocabulary such as `job_number`,
`sales_order_number`, `source_order_id`, `tracking_number`, `customer_code`,
`version_code`, GovDocs SKUs, PACE templates, SiteFlow IDs, and shipment
identifiers. Those values are business or integration identifiers. They should
not automatically become primary keys.

## Legacy Findings That Drive This Design

The current production schema has:

- 34 tables
- 12 enum types
- 11 views
- 1 materialized view
- 2 functions
- 74 indexes
- 20 foreign keys
- 34 primary keys
- 11 unique constraints

Important structural issues:

- `jobs` uses `job_number` as the primary key, while many other tables use UUID
  `id` columns. This mixes business identity and database identity.
- `sales_orders` has both `id` and unique `sales_order_number`, but many child
  tables point at `sales_order_number`.
- `customers` has both `id` and unique `customer_code`; relationships use both
  patterns.
- `order_headers.job_id` points to `jobs.job_number`, so the column name says
  one thing while the constraint means another.
- `update_orders` duplicates much of `sales_orders`, which creates a second
  order-shaped source of truth.
- `siteflow_webhook_events` stores only `event_type`, `raw_data`, and
  `created_at`, which is not enough for idempotent processing, retry tracking,
  or operator recovery.
- Several foreign-key child columns have no obvious leading-column index in the
  schema dump. That creates avoidable join, update, and delete risk.

These issues are normal for a first major production system. The rebuild should
use them as a map of where the new design needs stronger boundaries.

## Schema Namespaces

Use PostgreSQL schemas for coarse ownership boundaries. Avoid putting the entire
new system in `public`.

Initial schemas:

| Schema | Owns | Notes |
|--------|------|-------|
| `intake` | File/message intake, source identity, processing runs, validation failures | First implemented schema already maps here conceptually |
| `orders` | Canonical jobs, sales orders, order lines, order lifecycle state | App-owned order truth |
| `routing` | Route decisions that decide where validated work goes next | Includes Update machine/hand routing |
| `integrations` | Integration inbox/outbox records, SiteFlow mirror state, webhook processing | External IDs live here, mirrored locally |
| `ref` | Slow-changing reference data and validation lookups | Customers, SKUs, pricing, PACE mappings, ship methods |
| `shipping` | Shipment records, tracking updates, shipping reconciliation | Later slice |
| `billing` | Invoice items, postback files, financial exports | Later slice |
| `ops` | Audit logs, app activity, operational events, admin utilities | Not business source of truth |
| `auth` | Users, roles, permissions, API clients | Can stay small or be replaced later |

Implementation can start with only the schemas needed for the current slice.
The naming decision should still be made now so migrations do not need to be
renamed after core tables exist.

## Identity Rules

### Internal ID

Every app-owned entity should have an internal primary key:

```text
id uuid primary key
```

Use this for internal relationships and foreign keys.

Examples:

```text
orders.sales_orders.job_id -> orders.jobs.id
orders.sales_orders.customer_id -> ref.customers.id
orders.order_lines.sales_order_id -> orders.sales_orders.id
shipping.shipments.sales_order_id -> orders.sales_orders.id
intake.runs.source_id -> intake.sources.id
```

### Business Identifier

Business identifiers should be explicit fields with uniqueness and indexes where
the business requires it.

Examples:

```text
orders.jobs.job_number
orders.sales_orders.sales_order_number
ref.customers.customer_code
routing.update_order_candidates.version_code
integrations.siteflow_orders.siteflow_order_id
shipping.shipments.tracking_number
```

These values are useful for operators, external systems, reports, imports, and
human search. They should not be the default internal join key.

### External Identifier

External identifiers should be stored as immutable evidence from the sending
system when possible.

Examples:

```text
source_order_id
siteflow_order_id
pace_job_number
aws_bucket
aws_key
aws_etag
webhook_event_id
tracking_number
```

Use unique constraints only when the external system guarantees uniqueness in the
scope we care about. If the guarantee is batch-scoped, make the uniqueness
batch-scoped.

## Foreign Key Rules

Foreign keys are database-enforced relationships. They prevent child records
from pointing at parent records that do not exist.

Use a foreign key when all of the following are true:

- the parent row is owned by this application
- the child row cannot be valid without that parent
- the relationship is stable enough to be enforced by the database
- the application can create the parent before the child in a normal transaction

Do not use a foreign key only because two columns have matching text.

Good FK candidates:

```text
intake.runs.source_id -> intake.sources.id
intake.validation_errors.run_id -> intake.runs.id
orders.sales_orders.job_id -> orders.jobs.id
orders.order_lines.sales_order_id -> orders.sales_orders.id
routing.update_order_candidates.update_batch_id -> routing.update_batches.id
routing.route_decisions.order_candidate_id -> routing.update_order_candidates.id
integrations.siteflow_orders.sales_order_id -> orders.sales_orders.id
```

Weak FK candidates:

```text
siteflow_order_id -> anything internal
tracking_number -> shipments.tracking_number as a parent relationship
aws_key -> intake source rows as text
pace_job_number -> orders.jobs.job_number
```

Those are external or business identifiers. Store them, index them, and use them
for search or idempotency, but do not make them the default relational backbone.

## FK Index Rule

Every foreign-key child column must have a supporting index unless there is a
clear documented reason not to.

For example, if we create:

```sql
sales_order_id uuid not null references orders.sales_orders(id)
```

also create:

```sql
create index on orders.order_lines (sales_order_id);
```

This avoids slow joins and protects deletes/updates on parent tables from
scanning large child tables.

The legacy schema had several FK child columns without obvious leading-column
indexes. The rebuild should treat FK indexes as part of the table definition,
not as later tuning work.

## Delete and Update Rules

Default to restrictive relationships:

```text
ON DELETE RESTRICT
ON UPDATE RESTRICT
```

Use cascade only for records that are truly owned lifecycle children and have no
meaning without the parent.

Cascade candidates:

```text
intake.status_transitions -> intake.runs
intake.validation_errors -> intake.runs
routing.route_decisions -> routing.update_order_candidates
```

Restrict candidates:

```text
orders.sales_orders -> orders.jobs
orders.order_lines -> orders.sales_orders
shipping.shipments -> orders.sales_orders
integrations.siteflow_orders -> orders.sales_orders
```

Business data should rarely disappear automatically.

## Status Modeling

Use current status plus append-only transition logs.

Do not use full event sourcing for the first rebuild.

Pattern:

```text
table.current_status
table.status_updated_at

table_status_transitions
  id
  parent_id
  from_status
  to_status
  reason
  metadata jsonb
  changed_at
  changed_by
```

Use this for:

- intake runs
- order lifecycle
- SiteFlow processing
- Update routing
- postback/invoice processing

## JSON Rules

Use JSONB for evidence and snapshots, not for fields the app must regularly join,
filter, validate, or update independently.

Good JSONB uses:

- raw inbound webhook payload
- raw source row snapshot
- outbound SiteFlow payload snapshot
- validation metadata
- operator-facing diagnostic details

Bad JSONB uses:

- `sales_order_number`
- status
- route target
- `version_code`
- customer identity
- order line quantity
- SKU
- dates needed for filtering

If the app needs to ask a question often, make the answer a typed column.

## Enum Rules

Use TypeScript/domain enums in application code.

Use PostgreSQL enums only for stable domain values that rarely change and are
not expected to be configured by operators.

Postgres enum candidates:

- intake run status
- route target
- route reason
- insert method
- validation severity

Reference table candidates:

- ship methods
- customer-specific mappings
- SKU/product mappings
- return reasons
- configurable statuses owned by operations

If a non-engineer may need to change it, prefer a reference table.

## First-Pass Target Tables

This is not a final physical schema. It is the baseline table responsibility map
for the next implementation slices.

### `intake`

```text
intake.sources
  id
  source_system
  source_bucket
  source_key
  source_etag
  source_size
  copy_bucket
  copy_key
  file_name
  content_type
  content_length
  received_at
  unique(source_system, source_bucket, source_key, source_etag)

intake.runs
  id
  source_id
  status
  attempt_number
  started_at
  finished_at
  failure_reason
  metadata

intake.status_transitions
  id
  run_id
  from_status
  to_status
  reason
  metadata
  changed_at

intake.validation_errors
  id
  run_id
  row_number
  column_name
  code
  message
  severity
  raw_value
```

### `orders`

```text
orders.jobs
  id
  job_number
  customer_id
  source_run_id
  job_type
  sla_type
  status
  created_at
  completed_at
  unique(job_number)

orders.sales_orders
  id
  job_id
  customer_id
  source_run_id
  sales_order_number
  source_order_id
  order_type
  status
  route_target
  shipping fields as typed columns
  raw_order_snapshot jsonb
  unique(sales_order_number)

orders.order_lines
  id
  sales_order_id
  component_sku_id
  line_number
  description
  quantity
  weight
  item_type
  raw_line_snapshot jsonb

orders.status_transitions
  id
  sales_order_id
  from_status
  to_status
  reason
  metadata
  changed_at
```

### `routing`

```text
routing.route_decisions
  id
  subject_type
  subject_id
  route_target
  reason
  decided_by
  decided_at
  source_payload_id
  metadata
```

Update-specific routing tables are defined in
`docs/product/rebuild/update-machine-hand-routing-workflow.md`.

### `integrations`

```text
integrations.inbound_events
  id
  integration_name
  external_event_id
  idempotency_key
  event_type
  status
  received_at
  processed_at
  attempt_count
  failure_reason
  raw_payload jsonb
  unique(integration_name, idempotency_key)

integrations.outbound_requests
  id
  integration_name
  idempotency_key
  request_type
  status
  requested_at
  completed_at
  attempt_count
  failure_reason
  request_payload jsonb
  response_payload jsonb

integrations.siteflow_orders
  id
  sales_order_id
  siteflow_order_id
  status
  validation_status
  submission_status
  payload_snapshot jsonb
  response_snapshot jsonb
```

### `ref`

```text
ref.customers
  id
  customer_code
  name
  status
  external_id
  unique(customer_code)

ref.govdocs_skus
  id
  sku
  product_name
  material
  format
  page_count
  sheet_count
  weight
  status
  unique(sku)

ref.govdocs_pricing
  id
  sku_id nullable
  size
  media
  item_type
  price
  status

ref.pace_item_templates
  id
  code
  customer_id
  description
  press
  media
  size
  format
  status
  unique(code)
```

## Legacy Carry Forward Decisions

| Legacy Concept | Decision | Reason |
|----------------|----------|--------|
| `jobs` | Redesign | Keep `job_number`, add internal `id` |
| `sales_orders` | Redesign | Keep business fields, use internal FKs |
| `order_lines` | Redesign | Point to `sales_orders.id`, not `sales_order_number` |
| `order_headers` | Replace with intake source/run model | The useful concept is file traceability, not an order header table |
| `order_versions` | Drop/defer | Version management is now owned by another flow/codebase |
| `update_orders` | Replace with Update batch/candidate/route decision model | Avoid duplicate order table |
| `siteflow_webhook_events` | Redesign as integration inbound event processing | Need idempotency, processing status, failure detail, replay |
| `invoice_items` | Defer to billing slice | Large table and financial semantics need separate design |
| `postback_files` | Defer to billing/postback slice | Keep concept, redesign state and object storage relationship |
| `activity_logs` | Redesign under `ops` | Useful for audit, not business source of truth |
| `api_integration_logs` | Replace with integration request/event records | Text logs are not enough for durable retries |
| `gov_docs_skus` | Carry forward under `ref` | Slow-changing reference data |
| `gov_docs_pricing` | Carry forward under `ref`, redesign relationships | Should relate to SKU/pricing rules explicitly where possible |
| `pace_item_templates` | Carry forward under `ref` | Validation and integration mapping |
| `returns` | Defer to returns workflow | Not first slice |
| `shipments` | Defer to shipping slice | Important, but after order identity is stable |
| reporting views | Rebuild only after write model stabilizes | Views should serve known reporting needs, not define the domain |

## Migration Guidance

For the first rebuild slices:

1. Do not import production data by default.
2. Use fixtures and local snapshots for validation.
3. Create migrations for new schemas/tables only.
4. Keep legacy schema names out of new table names unless they are business terms.
5. Add indexes with the same migration that adds the relationship.
6. Document every uniqueness rule in application language before adding it.

## Open Questions

- Which `sales_orders` fields are truly canonical versus derived from shipping,
  SiteFlow, or postback workflows?
- Should `job_number` be generated before or after validation succeeds?
- Which status values are externally visible to operations?
- Are GovDocs pricing records SKU-specific, rule-specific, or both?
- What exact reporting views must exist at first cutover?

