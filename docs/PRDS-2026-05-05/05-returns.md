# PRD 05 — Returns Management & Weekly Reporting

**Parent:** [00-master.md](00-master.md)
**Module:** `returns`

## 1. Problem

A small fraction of shipped government documents are returned (wrong address, refused, damaged). Operators need to log returns against existing sales orders, classify them by reason, and we need to deliver a weekly returns summary to upstream stakeholders for credit-memo processing.

## 2. Users & primary workflows

- **Ops Coordinator** scans a return barcode (often non-standard format, e.g., `GD.01062817.2`) and files a return with a reason.
- **Cron** generates and delivers a weekly returns CSV to upstream every Wednesday afternoon.
- **Ops** can manually retrigger weekly reports or retry failures.

## 3. Goals

1. Accept returns against canonical sales orders even when scanned in non-standard formats.
2. Maintain a reasons catalog with active/inactive entries and usage analytics.
3. Deliver weekly returns reports to Zapier with retry on failure.
4. Distinguish report state (`PENDING`, `REPORTED`, `FAILED`) so retries don't double-send.

## 4. Non-goals

- Customer credit issuance (downstream finance handles).
- Photo/evidence attachments in V1.
- Customer-facing return portal.

## 5. Functional requirements

### 5.1 Endpoints

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/returns` | File a return — body: `{ salesOrderInput, reasonCode | reasonText, notes? }`. Auth required. |
| `GET` | `/returns` | Paginated list. |
| `GET` | `/returns/reasons` | Active reasons catalog. |
| `GET` | `/returns/sales-order/:input` | Resolve a (possibly non-canonical) input to a `SalesOrder` for UI lookup. |
| `POST` | `/returns/reports/weekly` | Manually trigger weekly report (admin). |
| `GET` | `/returns/pending-report` | Preview pending returns. |
| `GET` | `/returns/failed-report` | List returns whose last report attempt failed. |
| `POST` | `/returns/reports/retry-failed` | Reset failed → pending and re-run. |

### 5.2 Sales-order normalization

`SalesOrderNormalizerService.normalizeSalesOrderNumber(input)` accepts:
- `1062817` (raw 7-digit)
- `01062817` (zero-padded 8-digit)
- `GD.01062817.2` (prefixed/versioned barcode)
- Other vendor variants

Returns canonical 8-digit string + version, or rejects.

### 5.3 Return creation pipeline

1. Validate reason via `ReturnReasonsService.validateReason`.
2. `findOrCreateReason` — supports a free-text path that adds a new `ReturnReason` row marked needing-review.
3. Track usage via `trackUsage` (per-reason counters).
4. Normalize sales order input.
5. Verify SalesOrder exists.
6. Create `Return` row with `status = PENDING`, `reportStatus = PENDING`.

### 5.4 Weekly report (cron)

`@EnvironmentCron('0 17 * * 3', America/New_York)` — Wednesday 17:00 ET, prod-only, gated by `ENABLE_RETURNS_REPORT_CRON`:
1. Load returns with `reportStatus = PENDING` over the previous week (or specified date range).
2. Generate CSV in memory.
3. POST to Zapier (`returnsReport` webhook) with **RETRY_3X** (1s/2s/4s backoff) via shared `ZapierWebhookService`.
4. Success → mark all returns `REPORTED`; activity-log.
5. Failure → mark `FAILED`; activity-log; trigger error notification webhook.
6. Send a status notification webhook regardless (success/failure).

### 5.5 Reasons catalog

- `ReturnReason`: code (unique), label, category, isActive, usageCount, isCustom.
- Endpoint to list active reasons, sorted by usage desc.
- Free-text reasons create a custom row that admins later promote/decline.

## 6. Domain model

| Entity | Notes |
|---|---|
| `Return` | salesOrderId (ManyToOne), reasonId, notes, status (`PENDING`/`PROCESSED`), reportStatus (`PENDING`/`REPORTED`/`FAILED`), createdAt, reportedAt. |
| `ReturnReason` | code, label, category, isActive, usageCount, isCustom. |

## 7. Cross-feature contracts

- Reads: `orders.SalesOrder`.
- Calls: `shared.ZapierWebhookService` (RETRY_3X) for report; `notifications.NotificationService` for status/error pings (which themselves use the shared Zapier service).
- Writes: `Return`, `ReturnReason`, `ActivityLog`.

## 8. Non-functional requirements

- Cron must be idempotent: rerunning on a Wednesday doesn't re-send already-REPORTED returns.
- All Zapier outbound respects shared retry policy.
- Returns endpoints require `ops` or `admin` role.

## 9. Acceptance criteria

- Same return scanned twice creates one `Return` row (server-side dedup on (salesOrderId, scanWindow)).
- Cron failure leaves rows `FAILED`; manual retry succeeds and marks them `REPORTED`.
- Custom (free-text) reasons appear in the admin queue for promotion.
- Non-canonical scan format (`GD.01062817.2`) resolves to the right SalesOrder.

## 10. Open questions

- Should a return automatically reverse `SalesOrder.status` from SHIPPED back to RETURNED, or is the `Return` row just informational?
- Do we need photo/evidence storage in V1.5? (Default: no; track as backlog.)
- Stakeholder list for the status/error webhooks — confirm in onboarding.
