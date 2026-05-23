# WG Order Processor Rebuild Roadmap

## Purpose

This document defines a goals-first roadmap for rebuilding the WG Order Processor from the ground up. It is intentionally separate from the audit documents.

The audits explain why the current system is hard to trust. This roadmap defines what the replacement system must achieve, how the rebuild should be sequenced, and what conditions must be true before production cutover.

This is a product and delivery roadmap first. Technical implementation details should follow in a separate architecture plan once the goals, constraints, and migration strategy are agreed.

## Why Rebuild

The current app appears to have grown through successful patches rather than through a stable operating model. That creates three problems:

- behavior is difficult to reason about end-to-end
- deploys feel risky because failure modes are not well bounded
- hidden business rules are encoded in controllers, handlers, scripts, and integrations rather than in explicit workflows

The rebuild is not justified because the code is imperfect. It is justified because the current system does not create enough operational confidence to run core order processing with low supervision.

## Rebuild Charter

The rebuilt system must:

- process core order workflows predictably without routine manual babysitting
- make failures visible, diagnosable, and recoverable without ad hoc database fixes
- support safe, repeatable deployments with clear rollback paths
- isolate external vendor and integration failures from core order state
- preserve the business rules that matter while removing incidental complexity

The rebuild should not:

- become a big-bang rewrite with a single irreversible cutover
- attempt to modernize every secondary workflow before core order processing is stable
- treat framework changes as success if operator trust and runtime reliability do not improve

## Target Outcomes

These outcomes should be agreed before technical design begins.

### 1. Operational Trust

Operators should be able to let the system run unattended for normal processing windows. Exceptions should be visible and actionable.

Success signals:

- failed jobs and webhook events are surfaced automatically
- operators can tell where an order is stuck without reading logs manually
- replay and recovery steps are documented and routine

### 2. Deployment Confidence

Deployments should stop feeling like production bets.

Success signals:

- every deploy runs through automated quality gates
- changes can be rolled back without manual database repair
- releases are smaller and more frequent rather than bundled and high-risk

### 3. Processing Accuracy

The system must produce the right downstream side effects for orders, shipments, invoices, returns, and SiteFlow interactions.

Success signals:

- duplicate processing is prevented or safely absorbed
- invalid inbound data is rejected early with traceable reasons
- downstream financial and fulfillment data match source-of-record expectations

### 4. Observability and Auditability

Every important event should leave a trace that explains what happened and why.

Success signals:

- orders, jobs, webhooks, and queue jobs have correlation identifiers
- state transitions are visible in logs, metrics, and operator-facing tooling
- production issues can be reconstructed from system records rather than memory

### 5. Maintainability

The codebase must support change without unpredictable regressions.

Success signals:

- domain rules live behind explicit interfaces and workflows
- modules own clear responsibilities and data boundaries
- engineers can change one workflow without re-reading the whole app

## Non-Negotiable Product Constraints

The rebuild must preserve these realities:

- current order flow cannot stop while the replacement is being built
- external integrations such as SiteFlow, PACE, shipping, invoicing, and notifications remain business-critical
- some current behavior may be undocumented but still operationally required
- historical data must remain explainable during and after migration

## Guiding Principles

1. Rebuild by capability slice, not by framework layer.
2. Prefer strangler migration over big-bang replacement.
3. Put validation, idempotency, and observability at every boundary.
4. Make the domain model simpler than the current implementation, not more abstract.
5. Treat operator workflows as first-class product requirements.
6. Optimize for recoverability, not just successful happy paths.
7. Separate system-of-record decisions from transport and orchestration details.

## Discovery Phase

This is the first delivery phase, not a prelude to be skipped.

### Objectives

- identify the real business workflows the system must own
- uncover hidden rules currently embedded in handlers, scripts, and manual steps
- identify which systems own which data
- document the failure and recovery paths used in production today

### Workstreams

#### Workflow Mapping

Document the end-to-end lifecycle for:

- order intake and validation
- order enrichment and SKU resolution
- SiteFlow order creation and status updates
- job creation and production readiness
- shipment creation and shipping cost reconciliation
- invoice/postback processing
- returns
- notifications and exception handling

For each workflow, capture:

- trigger
- inputs
- business invariants
- side effects
- downstream dependencies
- failure modes
- current operator intervention steps

#### Integration Contract Inventory

Create a source-of-truth inventory for each external dependency:

- authentication model
- payload contract
- retry behavior
- timeout expectations
- idempotency requirements
- rate limits
- failure handling and alerting expectations

#### Data Ownership and Source-of-Record Mapping

For each major entity, define:

- canonical owner
- writable systems
- derived views
- reconciliation rules
- retention and audit requirements

#### Production Operations Review

Capture:

- recurring incidents
- scripts used during incidents
- manual repair steps
- high-risk deploy patterns
- places where restarts temporarily fix correctness issues

### Discovery Exit Criteria

Discovery is complete when:

- the top 5 business-critical workflows are mapped end-to-end
- every external integration has an explicit contract summary
- manual intervention points are documented with reasons
- system-of-record conflicts are named rather than implied
- stakeholders agree on what the new system must preserve

## Delivery Strategy

The rebuild should use a strangler approach with phased replacement of capabilities. The existing system remains in service while new slices are introduced behind clear boundaries.

### Recommended Strategy

- stabilize the current system only where required to reduce immediate business risk
- build the new platform around the highest-value workflow boundaries first
- run old and new logic in parallel where outcomes can be compared safely
- cut over one capability at a time with rollback criteria defined in advance

### Local Rebuild Track

Before any staging shadow run or production cutover work, every rebuilt slice should start in a local, non-production harness.

Local rebuild rules:

- use isolated local persistence and local object storage or fixtures
- use fake adapters for SiteFlow, PACE, shipping providers, postback storage, and other external systems
- disable outbound production writes and vendor calls by default
- drive the slice from repeatable fixtures or read-only production snapshots
- produce inspectable state, logs, and golden outputs that can be compared to current behavior
- promote the slice only after local replay, idempotency, and no-side-effect checks pass

The first local slice should be a thin vertical workflow, not a horizontal platform layer. A good first target is:

1. put one order-intake fixture into a Wallace-owned local/staging bucket that stands in for the customer-owned source bucket
2. trigger the order-intake Lambda from an S3 event fixture
3. have the Lambda fetch the file and copy it to a Wallace-owned internal bucket
4. have the Lambda notify the application with the source object reference, copied object reference, and event metadata
5. have the application validate the file and required business rules
6. assign job/order identity and idempotency keys
7. persist canonical sales-order and order-line state locally
8. generate the outbound SiteFlow payload locally
9. store the payload in a pending/local-only lifecycle state
10. expose status, errors, and replay behavior without submitting to SiteFlow

### Vertical Slice Definition

Each local slice should define:

- trigger and input fixture
- expected state transitions
- expected local outputs
- fake adapter behavior
- replay and idempotency case
- observable status and error states
- explicit list of blocked production side effects
- promotion criteria for staging/shadow validation

### Avoid

- replacing all modules at once
- sharing mutable business logic between old and new implementations
- migrating data and behavior in the same release unless rollback is trivial

## Capability Phases

### Phase 0: Program Setup and Guardrails

Goal: create the delivery conditions required for a safe rebuild.

Outcomes:

- named owner for the rebuild program
- agreed success metrics
- documented scope boundaries
- release gate checklist for every rebuilt slice
- current-state risk register linked to the audits

Deliverables:

- rebuild charter
- workflow inventory
- risk register
- migration decision log

### Phase 1: Ingress and Trust Boundary

Goal: ensure inbound data is authenticated, validated, traceable, and replayable.

Scope:

- API ingress
- webhook ingress
- file intake
- auth and authorization boundaries

Target outcomes:

- every inbound request/event has explicit validation
- every inbound event has a stable identity and idempotency policy
- invalid or suspicious payloads fail safely and visibly
- inbound processing can be replayed without duplicating side effects

Suggested cutover milestone:

- all new inbound processing routes pass through the new trust boundary before entering business logic

### Phase 2: Core Order Orchestration

Goal: move the core order lifecycle into explicit workflows with deterministic state transitions.

Scope:

- order creation
- order validation
- job creation
- production readiness
- exception routing

Target outcomes:

- order state transitions are explicit and observable
- hidden business rules are moved out of controllers and scripts
- operator-visible exceptions replace silent failures

Suggested cutover milestone:

- a defined subset of order types is processed end-to-end by the new orchestration path in parallel with old-path verification

### Phase 3: External Integrations

Goal: isolate vendor-specific behavior from the core domain.

Scope:

- SiteFlow
- PACE
- shipping providers and reconciliation
- invoicing/postback
- notifications

Target outcomes:

- integration adapters expose typed contracts and explicit failure behavior
- retries, timeouts, and fallback behavior are standardized
- vendor failures do not corrupt core workflow state

Suggested cutover milestone:

- each integration can be toggled or rolled back independently of the core workflow engine

### Phase 4: Operator Experience and Recovery Tooling

Goal: make the system operable by design.

Scope:

- dashboards
- status visibility
- replay tools
- queue inspection
- exception management

Target outcomes:

- operators can locate and understand failed work without direct DB access
- common recovery actions are supported by tooling, not one-off scripts
- support burden shifts from engineering-led investigation to guided operations

Suggested cutover milestone:

- at least 80% of recurring production recovery actions are supported by documented UI or CLI workflows

### Phase 5: Reporting, Secondary Workflows, and Decommissioning

Goal: migrate secondary concerns after core trust is established.

Scope:

- reporting
- exports
- low-frequency admin workflows
- legacy scripts and cron jobs

Target outcomes:

- remaining dependencies on the old system are removed intentionally
- legacy modules are decommissioned only after parity or retirement decisions are explicit

Suggested cutover milestone:

- old workflow ownership is retired capability by capability with signoff

## Migration and Cutover Plan

This is the highest-risk part of the rebuild and should be designed up front.

### Migration Model

Use coexistence rather than immediate replacement.

- old system remains the active production path at the start
- new slices are introduced at well-defined boundaries
- compare outputs in shadow or dual-run mode where possible
- cut over only after observable parity and operational readiness

### Required Decisions Per Capability

For each capability being rebuilt, define:

- system of record during transition
- whether dual-write is allowed
- whether shadow-read or shadow-process is possible
- rollback trigger
- rollback steps
- parity checks
- data reconciliation method

### Cutover Gates

Do not cut over a capability until all are true:

- local slice has passed the no-production-side-effects gate
- inbound validation is in place
- idempotency behavior is verified
- logs and metrics are wired
- alerting exists for primary failure modes
- operator runbook exists
- rollback path has been tested
- business owner signs off on parity checks

### Rollback Standard

Every cutover plan must answer:

- what state may already have changed
- whether duplicate downstream side effects are possible
- how replay is performed safely
- how operators will know rollback has succeeded

## Release Gates

Every rebuilt slice should pass the same production gates.

### Product Gate

- workflow purpose is documented
- business rules are explicit
- exception paths are defined

### Engineering Gate

- typed contracts at boundaries
- automated tests for core workflow behavior
- deterministic configuration and environment setup
- no hidden runtime dependencies on local scripts
- local harness exists for the slice with fake external adapters
- outbound production writes are disabled unless an explicit promotion gate enables them

### Reliability Gate

- structured logging with correlation IDs
- metrics and alerting for failures, retries, and backlog growth
- idempotency and replay behavior verified
- timeouts and retry behavior documented
- fixture replay and duplicate-input handling verified locally

### Operations Gate

- operator-facing status visibility exists
- runbook exists for top failure modes
- cutover and rollback checklist exists

## Success Metrics

These should be baselined against the current app before implementation planning starts.

- percentage of orders processed without manual intervention
- failed job/event detection time
- mean time to diagnose a production issue
- mean time to recover from a processing failure
- deploy frequency
- rollback frequency
- defect escape rate by workflow
- duplicate event/job rate
- operator hours spent on manual exception handling

## Major Risks

- hidden business rules are discovered late
- parity is assumed based on code shape rather than observed outcomes
- the team rebuilds technical layers before agreeing on workflow ownership
- the old system keeps expanding during the rebuild
- migration shortcuts create permanent dual-system complexity

## Decision Log Needed Before Technical Design

The following questions should be answered next:

1. Which workflows generate the most business pain or operational risk today?
2. Which workflows can be rebuilt independently without forcing a full cutover?
3. Which external systems are true systems of record?
4. Where is dual-run realistic, and where is it too dangerous?
5. What minimum operator tooling is required before any major cutover?
6. Which current workflows should be retired instead of rebuilt?

## Relationship to Existing Audit Documents

- `WG Order Processor API — Combined Audit (Claude Code + Codex).md` remains the defect register and current-state risk inventory.
- This document is the rebuild roadmap.
- A separate technical architecture plan should translate this roadmap into service boundaries, data model strategy, technology choices, and implementation sequencing.

## Useful Skills for Follow-Up Work

These skills are useful in later phases of the rebuild program:

- `github:github` for mining PR, issue, and review history to reconstruct hidden requirements and recurring incidents
- `Excel` for milestone planning, risk registers, dependency tracking, and operational scorecards
- `PowerPoint` for stakeholder communication and executive roadmap reviews
- `firecrawl` or `firecrawl-search` for vendor documentation research and external reference architecture research

No special skill was required to produce this roadmap because the source material was already local to the repository.
