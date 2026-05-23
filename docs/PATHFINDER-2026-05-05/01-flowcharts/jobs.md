# jobs — Flowchart

## Sources
- `apps/api/src/jobs/infrastructure/http/v1/jobs.controller.ts:1-291`
- `apps/api/src/jobs/jobs.module.ts:1-89`
- `apps/api/src/jobs/application/use-cases/update-job-status.use-case.ts:1-12`
- `apps/api/src/jobs/application/use-cases/update-job-sequence.use-case.ts:1-34`
- `apps/api/src/jobs/application/use-cases/get-job-details.use-case.ts:1-57`
- `apps/api/src/jobs/application/use-cases/mark-job-version-as-shipped-optimized.use-case.ts:1-247`
- `apps/api/src/jobs/application/handlers/job-ready-for-production.handler.ts:1-123`
- `apps/api/src/jobs/application/handlers/siteflow-orders-created.handler.ts:1-17`
- `apps/api/src/jobs/application/handlers/job-batches-created.handler.ts:1-261` (entirely commented out)
- `apps/api/src/jobs/domain/services/job-status.service.ts:1-58`
- `apps/api/src/jobs/domain/services/job-summary.service.ts:1-991`
- `apps/api/src/jobs/domain/services/job-number.service.ts:1-29`
- `apps/api/src/jobs/application/use-cases/get-jobs.use-case.ts:1-68`
- `apps/api/src/pace/application/use-cases/process-pace-parts.use-case.ts:1-306`

## Key Findings

**Core paths:**
- `JobNumberService.getNextJobNumber` (job-number.service.ts:11) — pessimistic lock on JobSequence, increments, pads to 7 digits.
- `ProcessPacePartsUseCase.execute` (pace/application/use-cases/process-pace-parts.use-case.ts:23) — generates promiseDate, creates initial PACE job with handpack part, fans out parts (createJobPart, createJobPartComponents), waits, then sets PACE job status `O` and per-part production status with retries.
- `JobStatusService.setStatus` (job-status.service.ts:18) — DB update + ActivityLogService log + emit `job.status.changed`. Sets `submissionDate`/`completedDate` on specific transitions.
- `MarkJobVersionAsShippedOptimizedUseCase.execute` — bulk-loads SalesOrders by job+version, filters by tracking + status, bulk-updates SalesOrder → SHIPPED, bulk-inserts Shipment with `ShipmentSource.MANUAL`.
- `JobSummaryService.generateJobSummary` (job-summary.service.ts:41) — listens to `job.create.job-summary`, parses CSV, builds JobPart/JobItem/JobShippingSummary, posts to Zapier.

**Dead/disabled code:**
- `JobBatchesCreatedHandler` — file body lines 18-261 entirely commented (confirms prior memory).
- `JobReadyForProductionHandler.@OnEvent` — also commented (line ~33). Active path is now via `PrintReadyPollingService` in siteflow.

**Events:**
- Emits: `job.status.changed`.
- Listens: `job.create.job-summary` (JobSummaryService), `siteflow.orders.created` (SiteflowOrdersCreatedHandler).

## Mermaid

```mermaid
flowchart TD
  A["POST /jobs/:jobNumber<br/>jobs.controller.ts:68"] --> B["ProcessPacePartsUseCase.execute<br/>pace/.../process-pace-parts.use-case.ts:23"]
  B --> C["computePromiseDate<br/>process-pace-parts.use-case.ts:50"]
  C --> D["PACE.createInitialJob (handpack=01)<br/>process-pace-parts.use-case.ts:89"]
  D --> E[("DB JobPart 01<br/>process-pace-parts.use-case.ts:116")]
  E --> F["loop: PACE.createJobPart<br/>process-pace-parts.use-case.ts:132"]
  F --> G["PACE.createJobPartComponents<br/>process-pace-parts.use-case.ts:154"]
  G --> H[("DB JobPart updated<br/>process-pace-parts.use-case.ts:179")]
  H --> I["PACE.updateJobStatus = O<br/>process-pace-parts.use-case.ts:201"]
  I --> J["PACE.updateJobPartProductionStatus + retry<br/>process-pace-parts.use-case.ts:257"]
  J --> K[("DB JobPart.isProcessed<br/>process-pace-parts.use-case.ts:266")]

  L["PATCH /jobs/:jobNumber/status<br/>jobs.controller.ts:93"] --> M["UpdateJobStatusUseCase<br/>update-job-status.use-case.ts:10"]
  M --> N["JobStatusService.setStatus<br/>job-status.service.ts:18"]
  N --> O[("DB jobs.status<br/>job-status.service.ts:40")]
  N --> P["ActivityLogService.logActivity<br/>job-status.service.ts:42"]
  N --> Q["emit job.status.changed<br/>job-status.service.ts:49"]

  R["POST /jobs/:jobNumber/versions/:v/mark-shipped<br/>jobs.controller.ts:205"] --> S["MarkJobVersionAsShippedOptimizedUseCase<br/>mark-job-version-as-shipped-optimized.use-case.ts:31"]
  S --> T[("DB SalesOrder bulk update<br/>line 113")]
  T --> U[("DB Shipment bulk insert source=MANUAL<br/>line 159")]

  V["evt siteflow.orders.created"] --> W["SiteflowOrdersCreatedHandler<br/>siteflow-orders-created.handler.ts:12"]
  W --> N

  X["evt job.create.job-summary"] --> Y["JobSummaryService.generateJobSummary<br/>job-summary.service.ts:41"]
  Y --> Z["S3 upload + Zapier POST<br/>job-summary.service.ts:120 / 979"]

  AA["GET /jobs/:jobNumber<br/>jobs.controller.ts:83"] --> AB["GetJobDetailsUseCase<br/>get-job-details.use-case.ts:16"]

  AC["JobBatchesCreatedHandler<br/>(entirely commented out)"]:::dead
  AD["JobReadyForProductionHandler<br/>@OnEvent commented"]:::dead

  classDef dead fill:#444,color:#fff,stroke-dasharray:5 5
```

## External Dependencies
- `pace.PaceOrderPort.createInitialJob/createJobPart/createJobPartComponents/updateJobStatus/updateJobPartProductionStatus/readJobPart/createJobShipments` — process-pace-parts.use-case.ts:89,132,154,201,257; jobs.controller.ts:156,171
- `siteflow.SiteflowApiPort.getLastBatchNumber` — job-summary.service.ts:165
- `siteflow.SiteflowApiAdapter.createBatchFromBucket` — job-ready-for-production.handler.ts:87 (handler currently disabled)
- `siteflow.BucketSortingService.sortBuckets` — job-ready-for-production.handler.ts:64
- `shared.ItemTemplateService.determineTemplate` — job-summary.service.ts:522 etc
- `shared.ActivityLogService` — job-status.service.ts:42
- `shared.S3Service.uploadToWGBucket` — job-summary.service.ts:120
- External: Zapier webhook — job-summary.service.ts:979

## Confidence & Gaps
- HIGH on PACE job-part orchestration and status mutations.
- `JobBatchesCreatedHandler` and `JobReadyForProductionHandler` are dead — production batch creation now lives in siteflow `PrintReadyPollingService`.
- Emitter of `job.create.job-summary` not located in jobs feature; likely emitted from orders or siteflow flows.
