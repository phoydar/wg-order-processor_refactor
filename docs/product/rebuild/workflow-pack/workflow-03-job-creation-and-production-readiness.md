# Workflow 03: Job Creation and Production Readiness

## Business Purpose

Group orders under a job number, generate the production artifacts needed for manufacturing, and move a job into a state where production batching can begin safely.

## Trigger

- order-processing completion for a new job
- SiteFlow submission and later production-readiness events
- internal job-related events such as batch creation

## Start State

- A job number exists
- Sales orders have been created and associated to the job
- Some or all orders may already be in SiteFlow

## End State

- The job has a clear production-readiness status
- bucket and batch work can be initiated in the intended order
- downstream job part or production artifacts are generated if required

## Happy Path

1. Order ingestion produces a job number and sales orders.
2. `OrderFileProcessedHandler` triggers job summary generation.
3. SiteFlow submission happens for the job’s sales orders.
4. Once orders are ready for production, bucket and batch logic is triggered.
5. Buckets are sorted into the expected processing sequence.
6. Batch creation is initiated in SiteFlow.
7. Local job state is updated to show bucket progress and processing context.
8. Follow-on handlers prepare job-part or production-related outputs.

## Exception Paths

- job summary generation fails in background
- production-ready signal never arrives or is inconsistent
- no buckets are found for a job that should be ready
- job-part follow-on logic appears incomplete, disabled, or partially implemented
- bucket ordering and production ordering diverge

## Systems Involved

- `JobNumberService`
- `OrderFileProcessedHandler`
- job summary service
- SiteFlow print-ready and batch creation services/handlers
- `JobReadyForProductionHandler`
- bucket sorting service
- batch and job repositories
- potential job-part creation and PACE-related follow-on logic

## Data and Source of Truth

| Entity | Created By | Source of Truth |
|--------|------------|-----------------|
| Job number | App | App database |
| Job summary / metadata | App | App database / generated views |
| Job processing state | App | App database |
| Bucket sequencing context | App + SiteFlow | Mixed; needs confirmation |
| Job parts / production artifacts | App | App DB + file outputs, where used |

## Known Business Rules

- Job numbers are generated centrally unless provided.
- Job summaries can run asynchronously in the background.
- Bucket order matters and is expected to match production system expectations.
- Some production follow-on behavior depends on SiteFlow readiness and batch creation.

## Manual Intervention Points

- checking why a job never became production-ready
- re-running summaries or production triggers
- diagnosing missing buckets or missing job parts
- confirming whether the job is blocked by SiteFlow, local state, or downstream production logic

## Current Pain Points

- The readiness flow appears fragmented across events, polling, and partially disabled handlers.
- Some job-part or batch follow-on code looks unfinished or commented out.
- The workflow boundary between “order submitted,” “ready for production,” and “production artifacts created” is not clean.

## Rebuild Goals

- Define a single explicit job lifecycle model.
- Separate summary/reporting concerns from production-readiness state.
- Make readiness transitions observable and deterministic.
- Clarify which downstream production artifacts are required, optional, or legacy.

## Parity Criteria

- Jobs are still grouped and sequenced correctly for production.
- Production ordering of buckets/batches remains correct.
- Operators can tell why a job is or is not ready.
- No production-critical side effect is lost during migration.

## Open Questions

- What exact event or condition should mark a job as ready for production?
- Which current handlers are still active in real production?
- Are job parts still authoritative or partially legacy?
- What production users depend on current job summaries and status fields?
