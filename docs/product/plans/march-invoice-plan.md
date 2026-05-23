# March 2026 Invoice Generation Plan

## Context

This plan covers generating the March 2026 GovDocs invoice while simultaneously addressing customer feedback from the February review and improving the overall process. The invoice is due to stakeholders by April 1st.

---

## Phase 1: Fix Known Data Issues (Before Invoice Generation)

These are bugs/gaps identified from the February invoice feedback that need to be fixed *before* we generate March data. Each fix should be verified against February data as a regression check.

### 1.1 Date Format Standardization → YYYY-MM-DD

**Problem:** Dates in the azure output files (and likely the DB views) use `M/D/YY` format (e.g., `2/6/26`). Customer requires `YYYY-MM-DD` with zero-padded month/day (e.g., `2026-02-06`).

**Where to fix:**
- Database views: `vw_invoice_freight_details_tab`, `vw_invoice_order_details_tab`, `vw_returns_report`
- Any ingestion jobs that write dates before they hit the views
- Azure export formatting layer (if dates are formatted at export time rather than in the view)

**QA Step:** Re-run February views after fix → confirm all date columns output `YYYY-MM-DD`.

### 1.2 Sales Order Number Formatting → Whole Numbers

**Problem:** Some sales order numbers reportedly have decimals or trailing digits (e.g., `01382849.0`). February azure exports looked clean, so this may be intermittent or originating in the freight files before they reach Azure.

**Where to fix:**
- Check the DB column type — if it's `numeric` or `float`, cast to `integer` or `varchar` in the views
- Add explicit `CAST(... AS INTEGER)` or `TRIM` in each view that outputs a sales order number
- Check the Azure export code for any float coercion

**QA Step:** `SELECT DISTINCT "Sales Order" FROM [each view] WHERE "Sales Order"::text LIKE '%.%'` — should return 0 rows.

### 1.3 First Class Flat Carrier Alignment

**Problem:** The freight tab correctly shows `USPS First Class Flat` for 4,157 February shipments, but the Order Details tab shows those same orders as `USPS MM` (or another carrier). The order details view needs to reflect the freight tab's carrier split.

**Where to fix:**
- `vw_invoice_order_details_tab` — the carrier assignment logic needs to join against the same source the freight view uses, or cascade the freight tab's carrier determination into order details
- Likely the order details view pulls carrier from the sales order record, while freight pulls from the shipment record. The shipment-level carrier is more accurate.

**QA Step:**
```sql
-- Every carrier in freight should appear in order details with matching counts
SELECT f.carrier, COUNT(DISTINCT f."Sales Order") as freight_orders,
       COUNT(DISTINCT od."Sales Order Number") as detail_orders
FROM vw_invoice_freight_details_tab f
LEFT JOIN vw_invoice_order_details_tab od
  ON f."Sales Order" = od."Sales Order Number" AND f.carrier = od.carrier
GROUP BY f.carrier
```

### 1.4 M/MH Quantity Reconciliation

**Problem:** The combined M + MH quantities don't always match the USPS MM order count in the freight tab. Discrepancies may come from reruns, rework, or spoilage lines.

**Where to investigate:**
- Compare `COUNT(DISTINCT "Sales Order") FROM freight WHERE carrier = 'USPS MM'` vs `COUNT(*) FROM mh UNION COUNT(*) FROM m`
- Identify the delta records — are they reruns? Spoilage? Cancelled-then-reshipped?
- Decision needed: should rework/spoilage lines be included in M/MH reporting?

**QA Step:** Document the February delta. Get Jessica (finance) to confirm which records are valid vs. noise. Use that to define the rule for March.

---

## Phase 2: Generate March Invoice Data

Execute on or around March 31st. Each step produces a dataset that feeds the final XLSX.

### 2.1 Pull Automated Datasets (DB Views)

| Dataset | Source | Notes |
|---------|--------|-------|
| **Order Details** | `vw_invoice_order_details_tab` | Filter: March shipment dates |
| **GovDocs Freight** | `vw_invoice_freight_details_tab` | Filter: March shipment dates |
| **Returns** | `vw_returns_report` | Filter: March return dates |
| **MH** | `vw_sales_orders_insert_and_ship_via` WHERE Version = 'SH' | March USPS MM hand-insert |
| **M** | `vw_sales_orders_insert_and_ship_via` WHERE Version != 'SH' | March USPS MM machine-insert |

### 2.2 UPS Assessorial Fees (Manual + Automated Hybrid)

Since the UPS EDI feed is still **blocked**, this remains a manual pull:

1. Log into [UPS Billing Portal](https://billing.ups.com)
2. Pull Adjustments reports for March: Address Corrections, Shipping Charge Corrections, Residential Adjustments, Undeliverable Returns
3. Import via `api/v1/shipments/import-ups-invoices`
4. Verify data lands in `ups_invoices` table
5. Run `vw_ups_accessorial_fees` view to generate the assessorial fees dataset

### 2.3 Returns Invoice Date Matching

- After UPS invoice import, verify all March returns have a matching `Invoice Date` from the `ups_invoices` table
- Flag any returns with missing invoice dates (rows 4, 5, 15 in February had blanks)
- Decision: hold invoice until all dates are populated, or note the gap?

### 2.4 Event Setup Fees Calculation

Per REQ-014/REQ-015:
- Count distinct PACE jobs per Daily/Large job → 1 setup fee each
- Update jobs: `(# PACE jobs - 1)` since 2 PACE jobs = 1 update
- Exclude: CASS jobs, Machine/Hand flow jobs (RecStatus=9, Version=SH from OrderUpdates)

### 2.5 Generate Invoice XLSX

Produce the 7-sheet workbook:
1. **Invoice Summary** — totals, quantities, fee rollups
2. **Order Details** — all line items with pricing
3. **GovDocs Freight** — all shipments with markup calculations
4. **Returns** — return records with UPS invoice dates
5. **MH** — hand-insert USPS MM orders
6. **M** — machine-insert USPS MM orders
7. **UPS Assessorial Fees** — address corrections, residential, undeliverable

---

## Phase 3: Validation (Automated + Manual QA)

Run these checks against the generated data **before** delivering to stakeholders. Every check should produce a PASS/FAIL with details on failures.

### 3.1 Invoice Summary Validation

| Check | Rule | REQ |
|-------|------|-----|
| Event Setup Fee total | Matches calculated job count | REQ-016 |
| Returns QTY | = row count in Returns sheet | REQ-017 |
| Orders QTY | = row count in GovDocs Freight sheet | REQ-018 |
| UPS Returns Fees QTY | = "Undeliverable Returns" count in assessorial | REQ-019 |
| UPS Address Change Fees | = sum(Address Corrections + Residential Adjustments) | REQ-020 |
| Total Amount Due | = sum of all cost components | REQ-021 |

### 3.2 Cross-Sheet Consistency

| Check | Rule | REQ |
|-------|------|-----|
| Unique SOs (non-cancelled) in Order Details | = shipment count in Freight | REQ-023 |
| USPS MM orders in Order Details | all have $0.05 palletization line | REQ-024 |
| USPS MM envelope SKU | = $0.85 | REQ-025 |
| All freight rows | have complete cost data or all zeros | REQ-026 |
| 3rd party shipments | = $0 unless explicitly Wallace-billed | REQ-027 |
| Cancelled orders | excluded from freight | REQ-028 |
| All amounts | rounded to 2 decimals | REQ-029 |
| MH + M combined qty | = USPS MM order qty from freight | REQ-035 |
| All MH/M SOs | have Version populated | REQ-036 |
| MH/M | only contains USPS MM orders | REQ-037 |

### 3.3 Customer Feedback Checks (New for March)

| Check | Rule |
|-------|------|
| Date format | All date columns match `YYYY-MM-DD` regex |
| Sales order numbers | No decimals: `SO::text NOT LIKE '%.%'` |
| First Class Flat alignment | Carrier in Order Details matches Freight for every SO |
| M/MH reconciliation | Document any delta with explanation |

### 3.4 Assessorial Fees Validation

| Check | Rule | REQ |
|-------|------|-----|
| Address Corrections | Pass-through, no markup | REQ-030 |
| Residential + Undeliverable Returns | Incentives reduced by 50% | REQ-031 |
| All amounts | Rounded to 2 decimals | REQ-032 |

### 3.5 Returns Validation

| Check | Rule | REQ |
|-------|------|-----|
| Returns count | Matches invoice summary | REQ-033 |
| All returns | Have UPS Invoice Date populated | REQ-034 |

---

## Phase 4: Delivery & Review

1. **Internal review** — Patrick reviews validation report, spot-checks data
2. **Stakeholder draft** — Deliver draft XLSX + validation report to Jake, Allen, Nick
3. **Feedback window** — 1-2 business days for stakeholder review
4. **Final invoice** — Apply any corrections, re-validate, deliver final
5. **Azure upload** — Push final CSVs to Azure storage for data lake consumption

---

## Process Improvement Recommendations

### Immediate (This Month)

1. **Automate the validation report.** Build a script/service that runs all Phase 3 checks and outputs a pass/fail report alongside the invoice. Right now validation is manual — this is the single highest-ROI improvement. The codebase already has a validation engine scaffolded (REQ-016 through REQ-037 all checked off in the SOR), so this is about wiring it into a single runnable report.

2. **Add the customer feedback checks to the automated validation.** Date format regex, SO number format, carrier alignment across sheets — these should be permanent validation rules, not one-time fixes.

3. **Create a pre-generation checklist CLI command.** Before generating the invoice, run a preflight that checks: UPS invoices imported? All returns have invoice dates? Date range filters correct? No orphaned shipments? This prevents the "generate, find problems, regenerate" cycle.

### Short-Term (Next 1-2 Months)

4. **Fix the First Class Flat carrier source of truth.** This is a data model issue — carrier should flow from shipment records (which the freight view uses) into order details, not from the sales order record. One source of truth eliminates the alignment problem permanently.

5. **Define the M/MH reconciliation rule.** Work with Jessica to decide: do reruns/spoilage get their own line items, get excluded, or get a separate section? Document the decision and encode it in the view.

6. **UPS EDI integration unblock.** This is the last major manual step. Every month someone has to log into the UPS portal, pull 4 reports, and import them. When the EDI feed comes online, this entire step disappears. Push on getting the EDI feed activated — the code is already written and tested.

### Medium-Term (Next Quarter)

7. **End-to-end integration test with February data.** Use the February samples as a fixture. Generate an invoice from the raw data, compare it to the known-good February final, and assert they match. This becomes your regression test for any future view/logic changes.

8. **Schedule-triggered generation.** REQ-002 says the system should auto-execute on the last day of each month. Wire up the existing Bull queue to trigger invoice generation on a cron schedule, with the validation report emailed automatically.

---

## Working Session Plan

Here's how I suggest we walk through this together:

| Session | Focus | Deliverable |
|---------|-------|-------------|
| **1** | Fix date formatting in views + verify | Updated SQL, verified against Feb data |
| **2** | Fix SO number formatting + First Class Flat alignment | Updated SQL, cross-sheet validation passing |
| **3** | Investigate M/MH reconciliation with Feb data | Delta report for Jessica/finance review |
| **4** | Build automated validation report script | Runnable QA script that outputs pass/fail |
| **5** | Generate March invoice | Draft XLSX + validation report |
| **6** | Review, fix any issues, deliver final | Final invoice + Azure upload |
