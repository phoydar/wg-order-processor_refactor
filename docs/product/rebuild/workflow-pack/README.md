# WG Order Processor Workflow Inventory Pack

## Purpose

This pack is the first discovery artifact for the rebuild program. It captures the top 5 workflows in business terms, prefilled from the current repository, existing architecture notes, and source code.

It is not a final requirements document. It is a working inventory intended to:

- make the current system behavior explicit
- identify hidden business rules and system boundaries
- expose manual intervention points
- support slice selection for the rebuild

## How To Use This Pack

1. Review each workflow packet with operations and engineering together.
2. Mark anything incorrect, missing, or only true in special cases.
3. Resolve source-of-record conflicts before technical design starts.
4. Use the pain ranking and matrix to choose the first rebuild slice.

## Local Rebuild Rules

The rebuild should start locally before any staging shadow run or production deployment path.

- run rebuilt slices against local persistence and local object storage or fixtures
- use fake adapters for SiteFlow, PACE, shipping, postback storage, and any other side-effecting system
- disable outbound production writes, production credentials, and vendor calls by default
- use repeatable fixtures or read-only snapshots to compare local outputs against current behavior
- promote a slice only after local replay, idempotency, and no-side-effect checks pass

## Slice Selection Criteria

The first local slice should be:

- deterministic enough to test from fixtures
- narrow enough to run end-to-end without production dependencies
- valuable enough to validate the core domain model
- able to produce inspectable local state and golden outputs
- free of external production side effects

Recommended first local slice:

- order CSV intake from a customer-owned S3 source bucket through the order-intake Lambda, mimicked locally with Wallace-owned buckets
- validation
- processing attempt and job/order identity assignment
- sales-order and order-line persistence
- wall-number assignment
- local SiteFlow payload generation in a pending/local-only state

Real SiteFlow submission, webhooks, polling, print-ready handling, bucket/batch processing, S3 postback/archive writes, shipment reconciliation, and invoice generation should remain later slices.

## Top 5 Workflows

| Priority | Workflow | Why It Matters |
|----------|----------|----------------|
| 1 | [Order Intake and Validation](./workflow-01-order-intake-and-validation.md) | Core ingress path; determines whether downstream processing starts correctly |
| 2 | [SiteFlow Order Creation and Status Sync](./workflow-02-siteflow-order-creation-and-status-sync.md) | Most critical external production workflow |
| 3 | [Job Creation and Production Readiness](./workflow-03-job-creation-and-production-readiness.md) | Bridges order processing into production execution |
| 4 | [Shipment Creation and Shipping Reconciliation](./workflow-04-shipment-creation-and-shipping-reconciliation.md) | High correctness and financial impact |
| 5 | [Invoice and Postback Processing](./workflow-05-invoice-and-postback-processing.md) | Financial/reporting side effects and downstream closure path |

## Cross-Workflow Artifacts

- [Source-of-Record Matrix](./source-of-record-matrix.md)
- [Database Design Baseline](../database-design-baseline.md)
- [Update Machine/Hand Routing Workflow](../update-machine-hand-routing-workflow.md)

## Pain Ranking

This ranking is a starting point for discussion, not a final prioritization decision.

| Workflow | Operational Pain | Business Risk | Rebuild Leverage | Notes |
|----------|------------------|---------------|------------------|-------|
| Order Intake and Validation | High | High | Very High | Controls data quality, job number assignment, and entry into the platform |
| SiteFlow Order Creation and Status Sync | High | High | Very High | Core vendor integration with validation, submission, status, and batching side effects |
| Shipment Creation and Shipping Reconciliation | High | High | High | Touches tracking, statuses, and shipping cost correctness |
| Job Creation and Production Readiness | Medium-High | High | High | Needed for production flow, but parts of the current implementation look incomplete or disabled |
| Invoice and Postback Processing | Medium | Medium-High | Medium | Important financial workflow, but often better rebuilt after trust boundaries and core orchestration |

## Recommended Next Review Sessions

1. Order Intake and Validation
2. SiteFlow Order Creation and Status Sync
3. Shipment Creation and Shipping Reconciliation
4. Job Creation and Production Readiness
5. Invoice and Postback Processing

That sequence should expose the most important hidden rules early.
