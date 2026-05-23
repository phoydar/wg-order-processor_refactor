# Update Machine/Hand Routing Workflow

## Status

Accepted design direction for a future workflow slice.

Date: 2026-05-23

## Purpose

Define how monthly Update order files should be modeled in the rebuild without
recreating the legacy `update_orders` table.

The old PRD in `docs/product/rebuild/LEGACY_add-update-orders-processing-flow.md`
captured a real business need: Update files are validated by this app, handed to
a separate machine/hand flow, and some exceptions later need to enter the normal
SiteFlow path.

The weak part of the old design was the table shape. `update_orders` duplicated
many `sales_orders` fields and tried to act as both a holding table and an order
table. The rebuild should model Update work as validated candidates plus explicit
route decisions.

## Business Summary

Daily and Large order files are received on Tuesdays and Fridays. They always
route to SiteFlow after validation.

Update order files are received monthly. They are validated by this application,
then handed off to the machine/hand flow. That flow handles versioning, mailing
label work, invoice preparation, CASS verification, and machine-versus-hand
handling. Some orders are later identified as exceptions that must route back to
SiteFlow.

Exception reasons include:

- CASS rejects
- versions with quantities too low for the machine/hand flow
- manual business exceptions
- other operational reasons discovered during the monthly process

## Vocabulary

| Term | Meaning |
|------|---------|
| Update batch | One monthly Update file after intake and validation |
| Update order candidate | One parsed order from an Update file before final route resolution |
| Machine/hand flow | The default downstream flow for Update orders |
| SiteFlow exception | An Update order that leaves the machine/hand default path and goes through SiteFlow |
| Route target | The downstream workflow selected for an order candidate |
| Insert method | The physical handling method: machine, hand, or unknown |
| Version code | The Update order version identifier; 1:1 with sales order number within an Update batch |

## Key Design Decisions

- Do not create a new `update_orders` table that duplicates `sales_orders`.
- Model Update files as batches and candidates.
- Model the later exception list as route decisions.
- Keep route target separate from insert method.
- Keep `version_code`; it is required business data.
- Enforce 1:1 `sales_order_number` to `version_code` within each Update batch.
- Only candidates routed to SiteFlow should become normal SiteFlow processing
  inputs.
- Keep the machine/hand flow as a workflow/system name, not a person-specific
  dependency.

## Normal Routing Rules

| Intake kind | Default route target | Notes |
|-------------|----------------------|-------|
| Daily | `siteflow` | Direct SiteFlow path after validation |
| Large | `siteflow` | Direct SiteFlow path after validation |
| Update | `machine_hand_flow` | SiteFlow only for later exceptions |

## High-Level Flow

```text
Monthly Update CSV arrives
-> order-intake Lambda copies file and sends metadata
-> Orders API creates intake source and run
-> app fetches copied CSV
-> app validates file and row-level business rules
-> app creates Update batch and Update order candidates
-> app exports or makes available the validated file for machine/hand flow
-> batch waits for exception list
-> machine/hand flow sends sales order numbers that need SiteFlow
-> app records route decisions
-> selected candidates enter SiteFlow processing
-> non-selected candidates remain completed by machine/hand flow
```

## States

### Update Batch Status

```text
received
validating
validation_failed
validated
exported_to_machine_hand
awaiting_exception_list
exception_list_received
siteflow_exception_processing
completed
failed
```

### Update Candidate Status

```text
candidate_valid
candidate_invalid
routed_to_machine_hand
routed_to_siteflow
siteflow_processing
siteflow_processed
machine_hand_completed
failed
```

Use current status plus append-only status transitions. Do not use full event
sourcing.

## Route Targets

```text
siteflow
machine_hand_flow
manual_hold
```

`manual_hold` exists for cases where the app receives a valid candidate but an
operator must decide what to do before either downstream path starts.

## Route Reasons

```text
default_daily_large_siteflow
default_update_machine_hand
cass_reject
low_version_quantity
manual_exception
operator_override
test_mode
other
```

Do not combine actor and reason. For example:

```text
submitted_by = machine_hand_flow
reason = cass_reject
```

is better than:

```text
selected_by = cass_reject
```

## Insert Method

Insert method describes physical handling. It is not the same as route target.

```text
machine
hand
unknown
not_applicable
```

An Update order can default to `machine_hand_flow` even if its insert method is
not known at intake time.

## Version Rule

Within one Update batch:

- each candidate has exactly one `sales_order_number`
- each candidate has exactly one `version_code`
- `sales_order_number` and `version_code` are 1:1

Database constraints:

```text
unique(update_batch_id, sales_order_number)
unique(update_batch_id, version_code)
```

Do not make `version_code` globally unique unless operations confirms version
codes never repeat month to month.

## Proposed Tables

Physical schema names may change, but this is the target responsibility model.

### `routing.update_batches`

```text
id
intake_source_id
intake_run_id
customer_id
batch_name
batch_month
status
received_at
validated_at
exported_at
exception_list_received_at
completed_at
failure_reason
metadata jsonb
```

Indexes and constraints:

```text
fk intake_source_id -> intake.sources.id
fk intake_run_id -> intake.runs.id
index(status)
index(batch_month)
```

### `routing.update_order_candidates`

```text
id
update_batch_id
sales_order_number
source_order_id
version_code
insert_method
cass_status
candidate_status
default_route_target
final_route_target
route_reason
raw_order_snapshot jsonb
created_at
updated_at
```

Indexes and constraints:

```text
fk update_batch_id -> routing.update_batches.id
unique(update_batch_id, sales_order_number)
unique(update_batch_id, version_code)
index(update_batch_id, candidate_status)
index(update_batch_id, final_route_target)
```

### `routing.update_route_decisions`

```text
id
update_order_candidate_id
route_target
reason
submitted_by
submitted_at
decided_by
decided_at
source_payload_id
metadata jsonb
```

Indexes and constraints:

```text
fk update_order_candidate_id -> routing.update_order_candidates.id
index(route_target)
index(reason)
index(decided_at)
```

### `routing.update_exception_imports`

```text
id
update_batch_id
idempotency_key
submitted_by
submitted_at
status
accepted_count
rejected_count
failure_reason
raw_payload jsonb
```

This table records each exception-list submission so repeated submissions can be
detected and audited.

Indexes and constraints:

```text
fk update_batch_id -> routing.update_batches.id
unique(update_batch_id, idempotency_key)
index(status)
```

## API Shape

Avoid `release` language because the business operation is routing, not simply
unlocking a held record.

Suggested endpoint:

```text
POST /api/v1/update-order-batches/:batchId/route-decisions
```

Example payload:

```json
{
  "routeTarget": "siteflow",
  "reason": "cass_reject",
  "salesOrderNumbers": ["123456", "123457"],
  "submittedBy": "machine_hand_flow",
  "idempotencyKey": "2026-05-update-cass-rejects-v1"
}
```

Behavior:

1. Authenticate the caller as an internal/operator or trusted workflow client.
2. Validate `batchId` exists and is eligible for route decisions.
3. Validate every sales order number exists in the batch.
4. Reject duplicate sales order numbers in the request.
5. Create an exception import record.
6. Create one route decision per candidate.
7. Update candidate `final_route_target` to `siteflow`.
8. Queue selected candidates for SiteFlow processing.
9. Preserve an audit trail of accepted and rejected items.

Response:

```json
{
  "batchId": "uuid",
  "acceptedCount": 2,
  "rejectedCount": 0,
  "queuedForSiteFlowCount": 2
}
```

## Validation Rules

At intake:

- required Update file headers are present
- `sales_order_number` is present
- `version_code` is present
- `sales_order_number` is unique within the file
- `version_code` is unique within the file
- 1:1 sales-order-to-version mapping is valid
- rows parse into typed candidate data
- SKU/customer/ship-method references resolve where required

At exception import:

- batch exists
- batch is in a status that can accept exceptions
- every submitted sales order number exists in the batch
- the same candidate is not already routed to SiteFlow unless replay is explicit
- route reason is allowed
- request has a stable idempotency key

## Relationship To Canonical Orders

Update order candidates are not canonical `orders.sales_orders` rows by default.

Only candidates routed to SiteFlow should be promoted or projected into the
normal SiteFlow processing path. The machine/hand flow remains the default route
for monthly Update candidates.

If reporting later needs a unified view of all Daily, Large, and Update orders,
build an explicit read model rather than forcing every Update candidate into the
canonical SiteFlow order table.

## Operator Views Needed Later

An operator should eventually be able to see:

- Update batches by month/status
- validation failures for a batch
- all candidates in a batch
- candidate sales order number and version code
- default route and final route
- route reason and submitted-by source
- exception import history
- candidates queued to SiteFlow
- candidates completed by machine/hand flow

This does not need to be part of the first intake implementation, but the data
model should support it.

## Carry Forward From Legacy PRD

| Legacy Requirement | Rebuild Decision |
|--------------------|------------------|
| Persist full Update file | Yes, through intake source/run and raw snapshots |
| Store Update order rows | Yes, as candidates, not duplicate sales orders |
| Continue SKU-level detail | Yes, through candidate snapshots first; typed candidate lines only if needed |
| Submit selected sales order numbers | Yes, as route decisions |
| Queue selected records into normal flow | Yes, selected candidates enter SiteFlow processing |
| Track `selected_by` | Replace with `submitted_by`, `decided_by`, and `reason` |
| Track version | Yes, `version_code` is required and unique within batch |
| Lightweight UI | Later operator view |
| Dry run endpoint | Useful later, not first slice |

## Open Questions

- What file or API shape will the machine/hand flow use to return exception
  sales order numbers?
- Does the machine/hand flow need a generated export from this app, a copied file
  location, or both?
- Is CASS status returned per order, or only implied by the exception file?
- Can one exception import include multiple reasons, or should each reason be a
  separate submission?
- Which roles are allowed to override a route decision?
- Should machine/hand completion be reported back into this app, or is handoff
  enough for the first rebuild?

