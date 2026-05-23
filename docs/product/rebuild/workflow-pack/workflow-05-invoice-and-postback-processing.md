# Workflow 05: Invoice and Postback Processing

## Business Purpose

Generate postback files and invoice-related records so processed orders can be marked, reported, and handed off correctly for downstream financial or operational use.

## Trigger

- accepted-order postback behavior after validation success
- postback file generation requests
- asynchronous invoice-item generation jobs
- invoice marking endpoints for sales orders or jobs

## Start State

- Orders already exist locally and have progressed far enough to be posted back or invoiced

## End State

- postback file record exists and file content has been generated or uploaded
- invoice-item generation has completed or been queued
- sales orders are marked invoiced or posted where appropriate

## Happy Path

1. Accepted-order files may be moved or archived through postback behavior after validation.
2. A postback file is created or an existing postback file is uploaded/imported.
3. Relevant sales orders are identified and grouped for the postback.
4. The app writes a postback record and stores related metadata.
5. Invoice-item generation is queued asynchronously for large workloads.
6. Background workers process invoice-item generation with retries.
7. Invoice marking flows update sales orders or job-related sales orders as invoiced.

## Exception Paths

- accepted-order postback upload or delete operations fail
- queue service is unavailable and the workflow falls back to synchronous processing
- invoice-item generation fails after retries
- orders are already marked invoiced
- file generation succeeds but downstream invoice-item creation does not

## Systems Involved

- `PostbackFileService`
- postback repositories
- invoice item repository
- `InvoiceItemsQueueService`
- invoice-items Bull processor
- S3/object storage
- invoices controller/use cases
- activity logging

## Data and Source of Truth

| Entity | Created By | Source of Truth |
|--------|------------|-----------------|
| Postback file record | App | App database |
| Postback file contents | App | Object storage / exported file |
| Invoice item | App | App database |
| Invoiced flag on sales order | App | App database |
| Activity log for postback operations | App | App database / logs |

## Known Business Rules

- accepted-order postback can be skipped based on workflow flags
- accepted-order files are moved between storage locations
- invoice item generation is asynchronous when queue infrastructure is available
- the system retains a synchronous fallback for backwards compatibility
- invoice marking can happen by sales-order list or by job number

## Manual Intervention Points

- re-running failed invoice-item generation
- investigating missing or duplicated invoice items
- handling postback file upload/delete errors
- confirming whether an order was truly posted back or invoiced

## Current Pain Points

- File movement, postback state, invoice-item generation, and invoiced flags are tightly coupled.
- Queue-backed work improves responsiveness but introduces another operational dependency.
- Backwards-compatibility fallbacks can hide when infrastructure is unhealthy.
- Financial side effects may lag behind user-visible completion of a request.

## Rebuild Goals

- Separate file-lifecycle operations from financial state transitions.
- Make queue-backed work explicitly observable and replayable.
- Define a clean invoicing domain model rather than scattered flags and exports.
- Clarify whether invoice items are authoritative records or derived outputs.

## Parity Criteria

- Postback files are still generated, stored, and traceable.
- Invoice items remain complete and accurate.
- Orders can still be marked invoiced by both sales-order and job-based workflows if the business needs both.
- Background processing failures are surfaced clearly and recoverably.

## Open Questions

- Which consumer relies on the postback file versus the invoice-item records?
- What is the true downstream financial system of record?
- Are the synchronous fallbacks still desirable in production?
- Which parts of this workflow should be rebuilt early versus deferred until core orchestration is stable?
