# Handoff Prompts — Phase 4

One copy-pasteable `/make-plan` prompt per unified system from `03-unified-proposal.md`. Each block is self-contained: target component, exact call sites, supporting flowchart, and anti-pattern guards.

> Recommended sequencing: A → C → G → B → (D+E+F bundle) → H. Reasoning in section 7 of the unified proposal.

---

## A — Single ShipmentCreatorService

```
/make-plan Consolidate the duplicated ShipmentCreatorService into a single shipping-owned implementation.

Target unified component: apps/api/src/shipping/domain/services/shipment-creator.service.ts (canonical).
Single entry point: ShipmentCreatorService.createShipmentRecord (already exported by shipping-core.module.ts:31).

Call sites to rewrite:
- apps/api/src/orders/orders.module.ts:100 — remove provider for the orders-side ShipmentCreatorService.
- apps/api/src/orders/application/use-cases/mark-sales-order-as-shipped.use-case.ts:92 — inject the shipping service via ShippingCoreModule import; method signature unchanged.
- apps/api/src/jobs/jobs.module.ts:75 — import ShippingCoreModule; remove orders-side service reference.
- DELETE apps/api/src/orders/domain/services/shipment-creator.service.ts after merging its mapCarrierService helper (lines 23-36) and shipmentData.jobNumber fallback (lines 98-100) into the shipping copy.

Reference flowchart: PATHFINDER-2026-05-05/01-flowcharts/shipping.md.
Duplication evidence: PATHFINDER-2026-05-05/02-duplication-report.md §1.

Anti-pattern guards specific to this system:
- Do NOT introduce a ShipmentCreatorPort interface — there is no second implementation.
- Do NOT keep a thin orders-side facade "for backwards compat".
- Do NOT change createShipmentRecord's signature; consumers should compile unchanged.
```

---

## B — Single PACE job orchestration

```
/make-plan Consolidate the two parallel PACE job orchestrations into one PaceJobOrchestratorService driven by a PacePartsSource strategy. Confirm with product first whether the event-driven path stays.

Target unified component: apps/api/src/pace/application/services/pace-job-orchestrator.service.ts (NEW).
Single entry point: PaceJobOrchestratorService.run(jobNumber, source: PacePartsSource).

Call sites to rewrite:
- apps/api/src/pace/application/use-cases/process-pace-parts.use-case.ts:23 — becomes a 5-line wrapper that builds a JsonFilePacePartsSource and delegates.
- apps/api/src/jobs/application/handlers/job-parts-created.handler.ts:27 — becomes a 5-line wrapper that builds a JobPartRepositoryPacePartsSource and delegates. If product confirms only the HTTP-trigger path is wanted, DELETE this handler entirely instead.
- Add idempotency: before pace-order.adapter.ts:320 createInitialJob, query PACE for an existing job and short-circuit if present.
- The duplicated sequence to remove: createInitialJob (process-pace-parts.use-case.ts:89 ↔ job-parts-created.handler.ts:87), createJobPart loop (:132 ↔ :129), updateJobStatus 'O' (:201 ↔ :141), updateJobPartProductionStatus loop (:257 ↔ :156).

Reference flowchart: PATHFINDER-2026-05-05/01-flowcharts/pace.md and jobs.md.
Duplication evidence: PATHFINDER-2026-05-05/02-duplication-report.md §2.

Anti-pattern guards:
- Do NOT keep both orchestrations behind a feature flag.
- Do NOT build a registry of orchestrators — two switch arms or one strategy interface is enough.
- Do NOT introduce a new event "pace.job.orchestrated" unless there is already a listener; speculative events rot.
```

---

## C — shared.ZapierWebhookService

```
/make-plan Replace all per-feature Zapier webhook calls with a single shared.ZapierWebhookService that takes an explicit retry policy.

Target unified component: apps/api/src/shared/services/zapier-webhook.service.ts (NEW).
Single entry point: ZapierWebhookService.post(logicalName: string, payload: unknown, policy?: WebhookRetryPolicy).
Policy enum: FIRE_AND_FORGET (default for signaling) | RETRY_3X (exponential 1s/2s/4s).
URL resolution: by logical name from env vars only — no hardcoded URLs in source.

Call sites to rewrite:
- apps/api/src/postback/application/postback-file.service.ts:1325 → zapier.post('postbackFile', payload, FIRE_AND_FORGET).
- apps/api/src/siteflow/application/services/print-ready-polling.service.ts:207 → zapier.post('printReady', payload, FIRE_AND_FORGET). Move hardcoded URL to env.
- apps/api/src/shared/.../missing-poster-skus-webhook.service.ts:53 → zapier.post('missingPosterSkus', payload, FIRE_AND_FORGET). Move hardcoded URL to env.
- apps/api/src/returns/application/services/weekly-returns-report.service.ts:231 → zapier.post('returnsReport', payload, RETRY_3X). Delete the local sendToZapierWithRetry helper.
- apps/api/src/orders/.../zapier-webhook.service.ts:79 → fold into the shared service; this file becomes a thin re-export or is removed if no consumers reference it directly.
- apps/api/src/pace/infrastructure/adapters/pace-order.adapter.ts:289,551 → zapier.post('paceJobOpen', payload, FIRE_AND_FORGET).

Reference: PATHFINDER-2026-05-05/02-duplication-report.md §3 (full URL/retry inventory).

Anti-pattern guards:
- Do NOT build a generic webhook bus "for future providers". Zapier is the only target; design for it specifically.
- Do NOT leave any hardcoded zapier.com URLs in the codebase post-migration.
- Do NOT silently swallow errors in RETRY_3X paths — log on final failure.
```

---

## D — BulkUpdateRequestHandler<T> for data-imports

```
/make-plan Extract the duplicated 6-step bulk-update scaffold in data-imports.controller.ts into a generic BulkUpdateRequestHandler<T> and move row validation out of the controller.

Target unified component: apps/api/src/data-imports/application/services/bulk-update-request-handler.ts (NEW).
Single entry point: BulkUpdateRequestHandler.handle(files, { validator, dedupStrategy, bulkUpdateFn }).
Dedup strategies: 'per-file' | 'cross-file-keep-first' | 'cross-file-keep-last'.
Validator + dedupStrategy + bulkUpdateFn supplied per endpoint; structured per-file response shape preserved.

Call sites to rewrite:
- apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts:138 (updatePosterCheckCodes) — config + handler call. Move inline validation at lines 164-174 to a new validator file.
- apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts:264 (updateOrderTrackingFromPostback) — same; validation at lines 308-323 → validator file. Use cross-file-keep-last.
- apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts:432 (updateOrderVersionFromCsv) — same; validation at lines 477-487 → validator file. Use cross-file-keep-first.

Reference flowchart: PATHFINDER-2026-05-05/01-flowcharts/data-imports.md.
Duplication evidence: PATHFINDER-2026-05-05/02-duplication-report.md §4.

Anti-pattern guards:
- Do NOT build a "generic data-import framework". Three endpoints don't justify a framework — just one handler with three configs.
- Do NOT keep validation in the controller. Move it into per-endpoint validator modules.
- Do NOT change response shape; downstream UI depends on the per-file breakdown.
```

---

## E — shared.BulkUpdateHelper (raw SQL)

```
/make-plan Extract raw-SQL bulk-update implementations into a single shared.BulkUpdateHelper.

Target unified component: apps/api/src/shared/services/bulk-update-helper.ts (NEW).
Methods:
- bulkUpdateByCaseWhen({ table, key, fields, rows, batchSize })
- bulkUpdateByValues({ table, key, fields, rows, batchSize })
Both centralize string-escaping ('-quote → ''), batching, EntityManager binding, and error logging.

Call sites to rewrite:
- apps/api/src/shipping/application/use-cases/process-imb-tracking-csv.use-case.ts:160-175 → bulkUpdateByCaseWhen (batch 500, table sales_orders, key sales_order_number, field tracking_number).
- apps/api/src/data-imports/domain/services/transaction-columns-data-import.service.ts:143-170 → bulkUpdateByCaseWhen (batch 500).
- apps/api/src/data-imports/domain/services/sales-order-data-import.service.ts:151-168 → bulkUpdateByValues (batch 2000, fields insert_method/version/poster_check_code).

Reference: PATHFINDER-2026-05-05/02-duplication-report.md §5.

Anti-pattern guards:
- Do NOT build an ORM abstraction over TypeORM. The whole point of this helper is the bulk paths intentionally avoid ORM overhead.
- Do NOT change batch sizes per-call-site without measuring; current values were tuned for remote-DB latency.
```

---

## F — shared.CsvValidationService and always-via-wrapper parsing

```
/make-plan Add shared.CsvValidationService for row-level validation and ensure all CSV ingestion routes through CsvProcessorService.

Target unified components:
- apps/api/src/shared/services/csv-validation.service.ts (NEW) — schema-driven row validator.
- Existing apps/api/src/shared/services/csv-processor.service.ts:18 — used by every CSV path.
Single entry point for parsing: CsvProcessorService.processFile (no direct csv-parse calls outside shared/).

Call sites to rewrite:
- apps/api/src/shipping/application/use-cases/process-imb-tracking-csv.use-case.ts:79 — replace direct csv-parse with CsvProcessorService.processFile, then pass rows through CsvValidationService with the IMB row schema. Move the inline validation logic at lines 97-151 into the validator.
- apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts (validation at 164-174, 308-323, 477-487, 625-670) — addressed jointly with system D; validators consume CsvValidationService.
- apps/api/src/orders/.../order-validation.service.ts — keep its domain rules (SKU lookup, ship-method checks); refactor only the row-shape checks to delegate to CsvValidationService.

Reference: PATHFINDER-2026-05-05/02-duplication-report.md §6.

Anti-pattern guards:
- Do NOT rebuild OrderValidationService from scratch. Its business rules are domain-specific and stay in orders.
- Do NOT introduce a validation framework. A small Zod-or-equivalent schema runner is enough.
- Do NOT leave any direct csv-parse imports outside shared/.
```

---

## G — Status-event taxonomy

```
/make-plan Define a unified status-event taxonomy and emit a missing ShipmentStatusChangedEvent. Audit and de-duplicate handler chains for order.status.printready.

Target unified component: apps/api/src/shared/events/status-events.ts (NEW).
Typed events: JobStatusChangedEvent, OrderStatusChangedEvent, ShipmentStatusChangedEvent, all named {entity}.status.{newStatus}.

Call sites to rewrite:
- apps/api/src/jobs/domain/services/job-status.service.ts:49 — emit typed JobStatusChangedEvent (replace string-keyed emit).
- apps/api/src/siteflow/application/use-cases/handle-siteflow-webhook.use-case.ts:93 — emit typed OrderStatusChangedEvent.
- apps/api/src/shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts — ADD a ShipmentStatusChangedEvent emit immediately after the create/update at the I-node in shipping.md flowchart (handle-shipment-shipped-webhook.use-case.ts around the save calls at :137 and :183).
- apps/api/src/realtime/gateways/job-status.gateway.ts:222,226 — switch to typed listeners.
- apps/api/src/siteflow/application/handlers/siteflow-order-status-printready.handler.ts:95 — Zapier post moves into a single dedicated listener using system C's ZapierWebhookService. Verify there is no double-fire happening today.

Reference flowchart: PATHFINDER-2026-05-05/01-flowcharts/siteflow.md, shipping.md, jobs.md.
Duplication evidence: PATHFINDER-2026-05-05/02-duplication-report.md §8.

Anti-pattern guards:
- Do NOT build an event-bus framework. The current EventEmitter is sufficient.
- Do NOT create per-status concrete event classes (JobStatusOEvent, …). One class with a status field is enough.
- Do NOT change consumer signatures broadly; adapt listeners individually.
```

---

## H — ActivityLogService adoption backfill

```
/make-plan Backfill ActivityLogService calls in the modules that currently skip it. No new service.

Target component: existing apps/api/src/shared/services/activity-log.service.ts.
Goal: every critical state mutation logs an audit entry.

Call sites to add logging:
- apps/api/src/shipping/application/use-cases/handle-shipment-shipped-webhook.use-case.ts — log SHIPMENT_CREATED / SHIPMENT_UPDATED at the create/update branches.
- apps/api/src/siteflow/application/use-cases/handle-siteflow-webhook.use-case.ts:54 — log ORDER_STATUS_CHANGED inside handleOrderStatusUpdated.
- apps/api/src/data-imports/infrastructure/http/v1/data-import.controller.ts (bulk endpoints) — log IMPORT_JOB_STARTED / COMPLETED / FAILED. Best done as part of system D's BulkUpdateRequestHandler so all three endpoints get it for free.

Reference: PATHFINDER-2026-05-05/02-duplication-report.md §9.

Anti-pattern guards:
- Do NOT introduce a @LogActivity decorator. Call sites are few enough that explicit calls read better.
- Do NOT log inside tight loops. Log once per operation, not per row.
- Do NOT change existing log payload shapes; downstream activity-log queries depend on them.
```
