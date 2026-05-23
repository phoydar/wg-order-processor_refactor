# pace — Flowchart

## Sources
- `apps/api/src/pace/pace.module.ts:1-35`
- `apps/api/src/pace/infrastructure/http/v1/pace.controller.ts:1-15`
- `apps/api/src/pace/infrastructure/http/v1/pace-proxy.controller.ts:1-58`
- `apps/api/src/pace/infrastructure/adapters/pace-order.adapter.ts:1-908`
- `apps/api/src/pace/application/services/pace-proxy.service.ts:1-251`
- `apps/api/src/pace/application/use-cases/process-pace-parts.use-case.ts:1-306`
- `apps/api/src/pace/domain/services/pace-shipment-mapping.service.ts:1-184`
- `apps/api/src/jobs/application/handlers/job-parts-created.handler.ts:1-198`
- `apps/api/src/jobs/application/handlers/job-batches-created.handler.ts:1-261` (entirely commented)
- `apps/api/src/shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts` (createPaceShipment commented)

## Key Findings

**HTTP entry points:**
- `POST /api/v1/pace/job/:jobNumber` (pace.controller.ts:11) → `ProcessPacePartsUseCase.execute`.
- `ALL /api/v1/pace/proxy/*path` (pace-proxy.controller.ts:14) → `PaceProxyService.forwardRequest` (Basic Auth guard, generic forwarder).

**Adapter (pace-order.adapter.ts):**
- `makeAuthenticatedRequest` (:124) — token caching + retry + connection error handling.
- `createInitialJob` (:320), `createJobPart` (:407), `createJobPartComponents` (:473), `updateJobStatus` (:515 — Zapier webhook on status='O' :551), `updateJobPartProductionStatus` (:599), `readJobPart` (:507), `createJobShipment` (:666), `createJobShipments` (:756 bulk loop).

**Active inbound callers:**
- `ProcessPacePartsUseCase.execute` (process-pace-parts.use-case.ts:23) reads `{jobNumber}_PACE_parts.json` and walks createInitialJob → createJobPart loop → updateJobStatus 'O' → updateJobPartProductionStatus loop.
- `PaceJobCreatedHandler.@OnEvent('job.parts.saved')` (job-parts-created.handler.ts:27) — duplicate orchestration of the same sequence.
- `JobsController.createJobShipments` → `paceOrderAdapter.createJobShipments` (jobs.controller.ts:171).
- `siteflow-api.controller.ts:246` → `paceAdapter.createJobPart` in `processUnprocessedBatches`.

**Dead code:**
- `JobBatchesCreatedHandler` (entirely commented).
- `shipping.handle-shipment-shipped-webhook.use-case.ts` `createPaceShipment` — commented; shipments not pushed to PACE on webhook.

**Duplication call-out:** Two parallel orchestrations of "create initial job → parts → status → production status" exist (ProcessPacePartsUseCase and PaceJobCreatedHandler).

## Mermaid

```mermaid
flowchart TD
  E1["POST /api/v1/pace/job/:jobNumber<br/>pace.controller.ts:11"] --> UC["ProcessPacePartsUseCase.execute<br/>process-pace-parts.use-case.ts:23"]
  E2["evt job.parts.saved"] --> H1["PaceJobCreatedHandler.handle<br/>job-parts-created.handler.ts:27"]
  E3["POST /jobs/:jobNumber/shipments<br/>jobs.controller.ts:164"] --> JS["paceAdapter.createJobShipments<br/>pace-order.adapter.ts:756"]
  E4["POST /siteflow-adapter/.../process-unprocessed-batches<br/>siteflow-api.controller.ts:102"] --> JP["paceAdapter.createJobPart<br/>pace-order.adapter.ts:407"]
  E5["ALL /api/v1/pace/proxy/*<br/>pace-proxy.controller.ts:14"] --> PX["PaceProxyService.forwardRequest<br/>pace-proxy.service.ts:96"]

  UC --> A1["createInitialJob<br/>pace-order.adapter.ts:320"]
  UC --> A2["createJobPart loop<br/>:407"]
  UC --> A3["createJobPartComponents<br/>:473"]
  UC --> A4["updateJobStatus 'O'<br/>:515"]
  UC --> A5["updateJobPartProductionStatus<br/>:599"]

  H1 -.duplicate orch.-> A1
  H1 -.-> A2
  H1 -.-> A4
  H1 -.-> A5

  A4 --> Z["Zapier webhook on status=O<br/>:551"]

  A1 --> R["makeAuthenticatedRequest<br/>:124"]
  A2 --> R
  A4 --> R
  A5 --> R
  JP --> R
  JS --> SM["PaceShipmentMappingService<br/>pace-shipment-mapping.service.ts"] --> A6["createJobShipment<br/>:666"] --> R
  PX --> R

  R --> P[("PACE ERP API")]

  D1["JobBatchesCreatedHandler<br/>entirely commented"]:::dead
  D2["shipping createPaceShipment<br/>commented at handle-shipment-shipped-webhook.use-case.ts:140"]:::dead

  classDef dead fill:#444,color:#fff,stroke-dasharray:5 5
```

## External Dependencies (incoming)
- `jobs.PaceJobCreatedHandler` — job-parts-created.handler.ts:27
- `jobs.JobsController.createJobShipments` — jobs.controller.ts:171
- `siteflow.SiteflowApiController.processUnprocessedBatches` — siteflow-api.controller.ts:246
- `pace.ProcessPacePartsUseCase` — process-pace-parts.use-case.ts:23

## Confidence & Gaps
- HIGH on adapter surface and parallel-orchestration duplication.
- Exact PACE endpoint paths inferred from method names; not verified against PACE docs.
- Job batches → PACE path is dead; need product owner sign-off before deletion.
