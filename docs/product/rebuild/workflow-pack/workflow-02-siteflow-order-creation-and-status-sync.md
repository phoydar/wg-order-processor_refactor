# Workflow 02: SiteFlow Order Creation and Status Sync

## Business Purpose

Transform validated sales orders into SiteFlow-compatible orders, validate them, submit them to production, and keep local order state synchronized with SiteFlow lifecycle events.

## Trigger

- `order.file.processed` event after successful order ingestion
- direct SiteFlow adapter endpoints for special cases such as submission or resubmission
- inbound SiteFlow webhooks for status and shipment updates

## Start State

- Sales orders already exist in the local database for a job
- The job is eligible for SiteFlow processing and not in save-only mode

## End State

- Local SiteFlow order records exist
- Validated orders are submitted to SiteFlow when appropriate
- Status updates from SiteFlow are reflected locally
- Print-ready / bucket / batch follow-on work can begin

## Happy Path

1. `OrderFileProcessedHandler` loads sales orders for the job.
2. USPS weight checks may adjust shipping assumptions before submission.
3. `CreateSiteflowOrderUseCase` sorts orders by SLA and ship-via rules.
4. Wall numbers are assigned and persisted.
5. Sales orders are transformed into SiteFlow order payloads.
6. Local SiteFlow order rows are persisted in a pending-validation state.
7. Orders are validated in batches through the SiteFlow API.
8. Valid orders are submitted in batches unless save-only or test mode skips submission.
9. Local SiteFlow records are updated with validation/submission outcomes.
10. SiteFlow webhooks and polling flows update status and trigger production follow-on behavior.

## Exception Paths

- no sales orders found for a job
- weight-check adjustments change shipping assumptions unexpectedly
- SiteFlow validation fails for some orders
- submission retries exhaust
- webhook delivery is duplicated, delayed, malformed, or unauthenticated
- local status and SiteFlow status drift apart

## Systems Involved

- `OrderFileProcessedHandler`
- `CreateSiteflowOrderUseCase`
- `SiteflowOrderStepFactory` / pipeline steps
- SiteFlow API adapter
- S3 logo/presigned URL generation
- poster check service
- webhook controller and queue
- webhook processor and webhook use cases
- print-ready polling and bucket/batch logic

## Data and Source of Truth

| Entity | Created By | Source of Truth |
|--------|------------|-----------------|
| SiteFlow order payload | App | App DB copy + outbound payload definition |
| SiteFlow submission status | App + SiteFlow responses | Mixed; needs explicit authority rules |
| SiteFlow order ID | SiteFlow submission response | SiteFlow, mirrored locally |
| Wall number | App | App database |
| Bucket / batch operational state | SiteFlow + app mirroring | Likely SiteFlow operational truth |

## Known Business Rules

- Orders are sorted by SLA group first, then by ship-via/carrier class.
- Wall numbers are assigned in groups of seven.
- Validation happens before submission, in batches.
- Test mode and save-only mode suppress submission.
- Print-ready behavior eventually drives bucket and batch creation.

## Manual Intervention Points

- resubmitting failed or pending SiteFlow orders
- diagnosing validation failures
- reconciling local status with SiteFlow status
- handling print-ready or bucket issues when jobs stall

## Current Pain Points

- The workflow mixes transformation, persistence, validation, and submission in one pipeline.
- Operational truth is shared between local DB state, SiteFlow API state, webhooks, and polling.
- Status sync and production-readiness transitions are not clearly unified.
- Webhook security and idempotency have been identified as risk areas in audits.

## Rebuild Goals

- Split order transformation, validation, submission, and status sync into explicit sub-workflows.
- Define one local lifecycle model for SiteFlow-bound work.
- Make webhook authentication, validation, idempotency, and replay first-class concerns.
- Remove ambiguity about whether polling or webhook events are authoritative for key transitions.

## Parity Criteria

- Orders reach SiteFlow with equivalent business content.
- Validation failures are preserved or improved with better operator visibility.
- Submission retry behavior is explicit and safe.
- Local and SiteFlow statuses remain consistent enough to support downstream batching and shipping.

## Open Questions

- Which status transitions are authoritative from SiteFlow versus derived locally?
- Is polling still required once webhook handling is trustworthy?
- Which direct SiteFlow adapter endpoints are business-critical versus convenience paths?
- What rules decide whether a failed order is fixed, skipped, or resubmitted?
