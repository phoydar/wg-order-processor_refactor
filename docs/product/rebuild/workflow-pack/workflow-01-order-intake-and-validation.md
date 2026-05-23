# Workflow 01: Order Intake and Validation

## Business Purpose

Accept incoming order files, validate them, assign them to a job, and create the canonical sales-order records that drive the rest of production.

## Trigger

- CSV file created in the customer-owned S3 source bucket
- S3 `ObjectCreated` event triggers the order-intake Lambda
- Lambda fetches the file from the customer-owned bucket, optionally copies it to Wallace-owned storage, and notifies this application that a new CSV is ready for processing
- HTTP upload to the orders endpoint
- Optional flags such as test mode, provided job number, save-only mode, postback mode, and order date override

## Start State

- A CSV file exists in the customer-owned S3 source bucket
- The source S3 object key, bucket, ETag/version, and original customer upload context are available to the Lambda
- If the file is copied internally, the Wallace-owned bucket/key for that copied object is available to the application
- No downstream order records have been created yet for this processing attempt

## End State

- The file is either rejected with actionable validation errors
- Or valid sales orders are created under a job number and the downstream order processing event is emitted

## Happy Path

1. Customer uploads a CSV order file into the customer-owned S3 source bucket.
2. S3 emits an `ObjectCreated` event for the uploaded CSV.
3. The order-intake Lambda receives the event, verifies it is an eligible object, and reads the file from the customer-owned bucket.
4. The Lambda copies the file to Wallace-owned storage for internal custody, replay, and audit.
5. The Lambda calls the application with the source object reference, Wallace-owned copied object reference, and event metadata.
6. The application creates or reuses a processing attempt keyed by source bucket, source key, ETag/version, and customer/source context.
7. The application reads the CSV from the Wallace-owned copy or from a local fixture in the local rebuild harness.
8. `ProcessOrderFileUseCase` parses the CSV into records.
9. The effective order date is chosen from input, filename, or current date.
10. `ValidateOrderFileUseCase` calls `OrderValidationService`.
11. If valid, accepted-order postback behavior may occur via `order.validation.success`.
12. A transaction is opened for job number generation and order persistence.
13. If no job number was provided, the app generates one.
14. `ProcessValidatedOrderUseCase` creates sales orders and related records.
15. `order.file.processed` is emitted for downstream orchestration.

## Local Rebuild Intake Path

The first local rebuild slice should mimic the production shape without using production buckets or customer-owned infrastructure:

1. Put a real or fixture CSV into a Wallace-owned local/staging bucket that stands in for the customer-owned source bucket.
2. Trigger the Lambda from an S3 event fixture or SAM local invocation.
3. Have the Lambda fetch the file and copy it to a Wallace-owned local/staging internal bucket.
4. Have the Lambda call a local/non-production application intake endpoint with the source object reference, copied object reference, and metadata.
5. Have the application fetch or fixture-load the CSV, validate it, persist the processing attempt, and either reject or continue processing.
6. Stop after local sales-order/order-line persistence and local SiteFlow payload generation.

The current Lambda testing notes in `apps/api/infrastructure/aws/lambdas/s3-event-handler/test-with-real-file.md` are useful for SAM/S3 testing against the real cross-account shape. For the rebuild harness, use Wallace-owned local/staging buckets to mimic both the customer source bucket and the Wallace internal copy. The production target flow is:

`customer upload -> customer-owned S3 source bucket -> Lambda -> Wallace-owned internal copy -> application intake endpoint -> application-owned validation and processing`

Production constraint:

- no customer-side bucket, upload, or notification changes are assumed
- the existing cross-account S3 trigger remains the production event source
- Wallace-owned buckets are used for internal copy/archive, replay, local testing, and staging mimicry
- any infrastructure-as-code export of the Lambda trigger must be treated carefully because AWS-generated templates may replace the real cross-account trigger with a placeholder bucket

Current Lambda status:

- as of 2026-05-19, the production Lambda can forward order metadata after copying the source CSV into `govdocs-new-orders`
- the forwarding was verified against a Zapier webhook using the shape the future application intake endpoint should accept
- the verified payload includes `source.bucket`, `source.key`, `source.eTag`, `source.size`, `copy.bucket`, `copy.key`, `file.name`, `file.contentType`, and `file.contentLength`
- the current application still receives the CSV file body through the existing upload path; the metadata forwarding is an additive proof of shape for the rebuild intake endpoint

## Validation Boundary

The Lambda should stay a transport and notification boundary. It can perform shallow checks such as:

- event type is supported
- object key/prefix is expected
- file extension/content type looks eligible
- object size is within allowed limits
- object exists and can be read
- event has enough metadata for idempotency

The application should own CSV parsing, business validation, processing-attempt state, pass/fail status, and whether downstream processing is allowed.

Preferred production flow:

1. Lambda sends one intake request to the application with the source S3 object reference, Wallace-owned copied object reference, and event metadata.
2. Application validates the file.
3. Application records validation success or failure against the processing attempt.
4. Application continues to processing only if validation passes.

Avoid making the Lambda call a validation endpoint, wait for success, and then call a separate processing endpoint as the normal path. That splits the workflow across two callers, makes retries harder to reason about, and creates a gap where validation can succeed but processing is never requested.

A separate validate-only mode can still exist for operator tools or local diagnostics, but it should reuse the same application validation path and should not be the normal Lambda handoff.

## Operational Assurance

The current Zapier webhook exists because the S3/Lambda handoff was hard to observe and a missed upload could mean a missed customer order. The rebuild should preserve that assurance, but make it system-owned instead of depending on Zapier as the primary signal.

Recommended controls:

- route S3 events through an SQS queue with a dead-letter queue before Lambda, where cross-account permissions allow it
- alarm on Lambda errors, throttles, age of oldest SQS message, and dead-letter queue depth
- require Lambda to fail the invocation when the application intake call fails or returns a non-2xx response
- create a processing-attempt record in the application before validation starts
- expose processing-attempt states such as `received`, `copied`, `validation_failed`, `processing`, `processed`, and `failed`
- alert when a copied file has no matching application processing attempt within a short threshold
- send human notifications from the app or AWS alarms using SNS/email/Slack/Zapier only as a notification channel, not as the source of truth

## Exception Paths

- S3 event is for an unsupported bucket, prefix, object type, or duplicate object
- Lambda cannot read the S3 object or cannot reach the application
- Lambda cannot copy the object into Wallace-owned storage
- application cannot fetch the S3 object from the Wallace-owned copy
- CSV parsing fails
- validation fails and returns aggregated errors
- save-only mode bypasses normal downstream flow
- postback is skipped or fails
- transaction fails after validation
- hidden business rules in controller or validation logic cause file rejection or silent behavior changes

## Systems Involved

- customer-owned S3 source bucket
- Wallace-owned S3 internal copy/archive bucket
- order-intake Lambda / S3 event handler
- Orders API controller
- `ProcessOrderFileUseCase`
- `ValidateOrderFileUseCase`
- `OrderValidationService`
- `ProcessValidatedOrderUseCase`
- `JobNumberService`
- unit-of-work / database transaction layer
- activity logging and notification side effects
- S3 postback/archive behavior for accepted files

## Data and Source of Truth

| Entity | Created By | Source of Truth |
|--------|------------|-----------------|
| Uploaded file metadata | Customer-owned S3 event + Lambda handoff | Customer-owned source object + Wallace-owned copied object + application processing attempt |
| Processing attempt context | Application intake endpoint | App database + logs |
| Job number | `JobNumberService` | App database |
| Sales order | Order processing pipeline | App database |
| Order lines | Order processing pipeline | App database |
| Validation error report | Application validation flow | App database / response + logs |

## Known Business Rules

- Test mode changes behavior and filename handling.
- A provided order date can override filename-derived dates.
- If no order date is provided, the app attempts to extract one from the filename.
- Validation can be bypassed in some special modes such as save-only.
- The order file enters a single transaction for job number generation and order creation.
- Lambda delivery must be idempotent; repeated S3 events for the same object should not create duplicate orders.
- Application validation is the gate for processing; Lambda should not own business validation decisions.

## Manual Intervention Points

- Review and repair rejected CSV files
- Investigate validation errors with incomplete context
- Re-run uploads when processing partially fails
- Handle issues around duplicate or misassigned job numbers
- Re-drive a Lambda/S3 event when the application was unavailable

## Current Pain Points

- Ingress behavior is controlled by multiple flags and hidden mode switches.
- Validation and processing still rely on weak typing in important places.
- Some business rules live outside an explicit workflow model.
- The workflow mixes ingestion, validation, file lifecycle side effects, and transaction orchestration.

## Rebuild Goals

- Create a single explicit trust boundary for files and inbound records.
- Standardize validation, idempotency, and processing-attempt tracking.
- Separate file acceptance from downstream orchestration cleanly.
- Make validation outcomes and retry rules visible to operators.
- Support the production-shaped S3/Lambda intake path locally with Wallace-owned buckets standing in for the customer-owned source bucket and Wallace internal copy.

## Parity Criteria

- Same valid files are accepted as today unless an intentional rule change is approved.
- Same invalid files are rejected with clearer reasons.
- Job number assignment remains correct and collision-free.
- Downstream workflows receive equivalent or better canonical order data.
- Duplicate S3 events for the same object do not create duplicate processing attempts or orders.
- Lambda handoff failures can be retried without losing or duplicating work.

## Open Questions

- Which upload flags are still truly required in production?
- What counts as a duplicate upload today?
- Which validation rules are business-mandated versus historical implementation artifacts?
- What operator steps exist after validation failure that are not captured in code?
- Should the application receive S3 object references only, or should Lambda upload file content for any non-production/local mode?
- What Wallace-owned bucket names, prefixes, and IAM boundaries should be used for local/staging source-bucket mimicry and internal copies?
