# WG Order Processor Rebuild Execution Plan

## Purpose

This document turns the rebuild roadmap into an execution plan. It is meant to answer four practical questions:

- what happens first
- who needs to own each kind of work
- how the rebuild is sequenced over the first 90 days
- what milestones must be met before deeper technical implementation begins

This plan stays goals-first. It does not lock in a final architecture. It defines the program structure needed to produce one safely.

## Planning Assumptions

- the current system remains in production during the rebuild
- the rebuild will be done incrementally, not with a single cutover
- the first priority is reducing uncertainty around workflows, contracts, and operational failure modes
- a small number of focused owners is better than a large committee
- some stabilization work on the current app will still be required to buy time for the rebuild

## Program Structure

The rebuild should be managed across five ownership lanes.

### 1. Product and Workflow Ownership

Responsible for:

- defining workflow scope
- resolving business rule ambiguity
- prioritizing capabilities by business value and pain
- signing off on parity and cutover readiness

Suggested owner:

- product owner, operations lead, or founder-level decision maker with authority over workflow tradeoffs

### 2. Domain and Architecture Ownership

Responsible for:

- translating workflow definitions into bounded capabilities
- defining the new system boundaries
- identifying system-of-record decisions
- approving migration patterns and cutover design

Suggested owner:

- lead engineer or principal engineer

### 3. Delivery and Migration Ownership

Responsible for:

- managing the phase plan
- coordinating dependencies between workstreams
- maintaining the risk register
- enforcing milestone gates and cutover discipline

Suggested owner:

- engineering manager, technical program owner, or the lead engineer if the team is small

### 4. Reliability and Operations Ownership

Responsible for:

- defining observability, alerting, recovery tooling, and runbook requirements
- documenting incident patterns from the current system
- validating whether the new slices are actually operable

Suggested owner:

- senior engineer with production responsibility, or operations lead working with engineering

### 5. Capability Delivery Ownership

Responsible for:

- delivering each rebuild slice
- validating workflow parity
- producing cutover and rollback plans

Suggested owner:

- engineer assigned per capability area such as ingress, core orders, SiteFlow, shipping, or reporting

## Execution Model

The plan should run in three stacked tracks.

### Track A: Discovery and Requirements

Purpose:

- remove ambiguity before architecture and implementation harden around the wrong assumptions

Outputs:

- workflow maps
- integration contract inventory
- source-of-record matrix
- risk register
- business rule decision log

### Track B: Stabilization for Breathing Room

Purpose:

- reduce immediate production risk in the current app so the rebuild is not constantly interrupted by emergency fixes

Outputs:

- limited set of must-do hardening fixes
- baseline monitoring and incident visibility improvements
- explicit freeze list for what will not be heavily refactored in the legacy app

### Track C: Rebuild Foundation and Capability Slices

Purpose:

- stand up the program guardrails and begin replacing the highest-value slices in sequence

Outputs:

- release gates
- migration templates
- local rebuild harness running with fixtures and fake integrations
- first rebuild slice ready for local implementation and verification

## First 90 Days

This sequence assumes the rebuild starts now and that the team is small enough to need tight prioritization.

## Days 0-30: Remove Ambiguity

Primary goal:

- understand what must be rebuilt before deciding how to rebuild it

Required outcomes:

- top 5 critical workflows mapped end-to-end
- external integration inventory completed
- top recurring production pain points documented
- baseline metrics defined for trust, reliability, and operator effort
- small legacy stabilization list approved

Work to complete:

- run workflow mapping sessions for orders, SiteFlow, jobs, shipping, invoicing, and returns
- document manual intervention points and the reasons they exist
- identify hidden business rules currently embedded in scripts, handlers, and controller logic
- create a system-of-record matrix for orders, jobs, shipments, invoices, and returns
- establish a rebuild decision log and risk register
- choose one person as final workflow arbiter when requirements conflict

Deliverables:

- workflow pack
- integration contract inventory
- source-of-record matrix
- current-state incident summary
- rebuild scorecard baseline

Exit criteria:

- the team can explain the current order lifecycle without reading code live
- the highest-risk unknowns are named and assigned owners
- the rebuild scope is defined in terms of workflows, not modules

## Days 31-60: Establish Program Guardrails

Primary goal:

- create the operating discipline required to rebuild safely

Required outcomes:

- release gates agreed
- migration and cutover template agreed
- first capability slice selected
- parity criteria defined for that slice
- legacy stabilization work completed or explicitly deferred

Work to complete:

- define the standard for validation, idempotency, observability, and rollback for every new slice
- stand up a local rebuild skeleton with isolated configuration, local persistence, fake vendor adapters, and fixture replay
- create the cutover checklist template
- decide which capability becomes the first slice
- define success metrics and parity checks for that slice
- set rules for changes to the legacy app during the rebuild
- decide what data can be shadow-read, shadow-processed, or dual-written

Deliverables:

- release gate checklist
- cutover and rollback template
- first-slice charter
- local runbook
- fixture pack
- fake adapter strategy
- legacy change policy
- parity scorecard definition

Exit criteria:

- no new rebuild work starts without a local no-side-effect model and later cutover model
- the team knows what “good enough to cut over” means for the first slice
- the legacy app has clear boundaries to prevent scope bleed

## Days 61-90: Build and Verify the First Local Vertical Slice

Primary goal:

- prove one narrow rebuild slice locally before any production deployment path is considered

Required outcomes:

- first capability slice broken into implementation milestones
- local execution model chosen for that slice
- no-production-side-effects gate verified
- operational requirements defined
- acceptance criteria approved by business and engineering owners

Work to complete:

- define the slice boundary in workflow terms
- identify data and side effects that must remain authoritative during transition
- implement fixture replay through the local slice harness
- verify fake adapter behavior for external systems
- define shadow-run or staged cutover mechanics for a later promotion step
- define operator visibility and recovery requirements
- prepare milestone plan for local build, local verify, staging shadow, cut over, and rollback

Deliverables:

- implementation-ready slice brief
- local slice harness
- slice acceptance tests
- golden output/parity report
- promotion plan for slice one
- operational readiness checklist
- milestone plan for execution

Exit criteria:

- slice one runs locally end-to-end with fixtures and fake integrations
- slice one can be replayed safely without duplicate local or external side effects
- the team has not committed to a full rewrite architecture prematurely
- business owner and technical owner both approve the slice scope

## Recommended Initial Capability Sequence

The first slices should be chosen by operational leverage, not by technical neatness.

### Slice 1: Local Order Intake to SiteFlow Payload

Why first:

- it is deterministic enough to run locally from fixtures
- it proves the core path from uploaded order data to canonical local state
- it produces an inspectable SiteFlow payload without submitting to SiteFlow
- it creates a reusable validation, identity, and replay pattern for later slices

Desired outcome:

- CSV intake from a customer-owned S3 source bucket through the order-intake Lambda, Wallace-owned internal copy/archive storage, application-owned validation, job/order identity, sales-order persistence, order-line persistence, wall-number assignment, and local SiteFlow payload generation run end-to-end locally with Wallace-owned buckets standing in for production buckets
- the app database is authoritative for local job number, sales order, order line, processing attempt, wall number, and local lifecycle state during this slice
- real SiteFlow submission, webhooks, polling, print-ready logic, bucket/batch logic, S3 postback/archive writes, and production vendor calls remain disabled

### Slice 2: Ingress and Trust Boundary

Why second:

- it gives immediate control over invalid input, duplicate processing, and poor traceability
- it creates a reusable entry point for every later workflow

Desired outcome:

- all inbound events and requests pass through a consistent validation and identity boundary

### Slice 3: Core Order Orchestration

Why third:

- this is the center of business behavior and the main source of hidden logic

Desired outcome:

- order state changes become explicit, observable, and reviewable

### Slice 4: SiteFlow and External Workflow Adapters

Why fourth:

- vendor interactions are high-risk and currently entangled with orchestration

Desired outcome:

- external behavior is isolated behind controlled contracts

### Slice 5: Shipping and Financial Reconciliation

Why fifth:

- it is business-critical but should sit on top of cleaner workflow state

Desired outcome:

- reconciliation becomes deterministic, auditable, and recoverable

### Slice 6: Operator Recovery and Reporting

Why sixth:

- this is where trust becomes visible to the business

Desired outcome:

- operators gain tooling that reduces dependence on engineering support

## Milestones

These are the milestone checkpoints I would use for the first stage of the program.

### Milestone 1: Rebuild Program Started

Definition:

- owners assigned
- roadmap approved
- decision log and risk register created

### Milestone 2: Discovery Complete

Definition:

- workflow maps completed
- integration inventory completed
- source-of-record conflicts documented
- top operational pain points ranked

### Milestone 3: Guardrails Locked

Definition:

- release gates approved
- cutover template approved
- legacy app change policy approved

### Milestone 4: First Slice Chosen

Definition:

- first slice charter written
- parity criteria approved
- local no-side-effect mode selected

### Milestone 5: First Local Slice Demonstrated

Definition:

- local harness runs one vertical slice end-to-end
- fixture replay produces expected local state and golden outputs
- fake external adapters are used for every side-effecting system
- real production credentials, deployments, and vendor calls are not required

### Milestone 6: First Slice Ready for Technical Design

Definition:

- workflow scope frozen
- acceptance criteria approved
- implementation milestones defined
- operational requirements documented

## Legacy App Policy During the Rebuild

Without a policy, the old app will keep absorbing business logic and weaken the rebuild.

Allowed in the legacy app:

- production safety fixes
- monitoring and observability improvements
- mandatory vendor compatibility changes
- minimal changes needed to support migration
- read-only fixture extraction or migration support needed to compare local rebuild outputs

Avoid in the legacy app:

- major refactors
- new business workflows unless absolutely required
- convenience features that belong in the new execution plan
- deeper entanglement of vendor-specific logic into core modules
- local rebuild work that requires production deployment, production credentials, or production vendor calls

## Cadence

I recommend the following operating rhythm.

### Weekly

- rebuild status review
- risk register review
- decision log review
- blocker review across ownership lanes

### Biweekly

- workflow review with business owner
- slice readiness review
- legacy scope control review

### Monthly

- executive or founder-level checkpoint on trust metrics, scope, and risks
- decision on whether to proceed, narrow scope, or change slice order

## Decision Framework for Prioritization

Use this order when two tasks compete:

1. Does it reduce operational risk now?
2. Does it reduce ambiguity about the future system?
3. Does it establish a reusable boundary for later slices?
4. Does it improve operator trust directly?
5. Is it just technically satisfying but not leverage-heavy?

If a task scores high only on technical neatness, it should usually wait.

## Dependencies and Blockers to Watch

- lack of a single workflow decision maker
- inability to reconstruct current manual exception handling
- unclear ownership of external-system data
- ongoing production fires consuming rebuild time
- pressure to commit to architecture before workflow discovery is complete

## Suggested Next Deliverables

After this execution plan, the next documents should be:

1. workflow inventory and workflow maps
2. source-of-record matrix
3. rebuild scorecard with baseline metrics
4. local rebuild runbook and fixture pack
5. first-slice charter
6. technical architecture plan for slice one only

## Useful Skills for the Next Step

- `Excel` would be useful if you want this execution plan converted into a working milestone tracker, RAID log, or scorecard workbook.
- `PowerPoint` would be useful if you want an internal roadmap deck for stakeholders.
- `github:github` would be useful if you want to mine old issues and PRs for hidden requirements and recurring failures before finalizing slice order.

No special skill was required to produce this document because the planning source material is local.
