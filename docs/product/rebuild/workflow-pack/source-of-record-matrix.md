# Source-of-Record Matrix

## Purpose

This matrix captures the likely system-of-record boundaries for the top rebuild workflows based on current code and docs. Several areas still need business confirmation.

## Matrix

| Entity / Concern | Created By | Updated By | Likely System of Record | Local Rebuild Mode | Can Shadow Safely? | Production Side Effect Risk | Fixture / Replay Source | Notes / Open Questions |
|------------------|------------|------------|--------------------------|--------------------|--------------------|-----------------------------|-------------------------|------------------------|
| Uploaded order file | Customer upload to customer-owned S3 source bucket | Lambda copy, postback/archive process | Customer-owned source object + Wallace-owned internal copy + application processing attempt | Wallace-owned local/staging buckets mimic the customer source bucket and internal copy | Yes, with copied fixtures | Medium if writing production archive locations; high if source bucket access fails | Historical order CSV samples and S3 event fixtures | Customer source bucket ownership is fixed; exact archival lifecycle still needs confirmation |
| Parsed order records | CSV processor / validation flow | Not usually updated directly | Transient in app memory, then SalesOrder DB rows | Parse from fixture into local state only | Yes | Low | Historical order CSV samples | Not a long-term record by itself |
| Job number | `ProcessOrderFileUseCase` via `JobNumberService` | App | App database | Generate locally and compare against historical expectations | Yes | Medium if sequence state is shared with production | Historical processed-file samples and job-number records | Must remain deterministic during migration |
| Sales order | Order processing pipeline | App, shipping workflow, invoicing workflow, cancellation flow | App database | Persist to isolated local DB | Yes | High if dual-written to production DB | Historical order CSV samples and current DB snapshots | Core entity for rebuild |
| Order lines | Order processing pipeline | Rarely updated later | App database | Persist to isolated local DB | Yes | High if dual-written to production DB | Historical order CSV samples and current DB snapshots | Derived from uploaded files |
| SiteFlow order payload/status | SiteFlow creation flow | App + SiteFlow webhook/status sync | Mixed: app DB for local state, SiteFlow for production workflow truth | Generate and store local pending payload; do not submit | Payload shadow only | High if submitted to SiteFlow | Historical order samples and saved SiteFlow payload examples | Must define exact authority during migration; real submission blocked until contract tests and shadow comparison pass |
| SiteFlow bucket/batch state | SiteFlow / webhook processing / batch creation | App + SiteFlow | Likely SiteFlow operational truth, mirrored in app DB | Fake webhook/batch fixtures only | Limited | High if webhook or batch action mutates production state | Captured webhook payload fixtures | Needs confirmation |
| Job production status | Job handlers and related events | App | App database | Model explicit local readiness states and transition logs | Yes | Medium if it triggers production side effects | Historical job lifecycle samples and handler event fixtures | Current readiness flow appears partially incomplete |
| Shipment record | Shipment webhook/manual shipping flow | App + webhook updates | App DB with external shipment event input | Fake shipment events against local orders | Yes, after order identity is stable | High if production orders are updated | Captured shipment webhook fixtures | Needs clear precedence rules with SiteFlow/PACE |
| Tracking number and ship date | Shipment webhook/manual updates | App | App database after external ingestion | Fake shipment updates against local orders | Yes, after duplicate handling is defined | High if production orders are updated | Captured shipment webhook fixtures | Duplicate or conflicting updates need rules |
| Shipping cost / negotiated cost | Shipment webhook and reconciliation use cases | App | App DB using external shipment data as input | Local reconciliation only | Limited until cost authority is defined | High financial/reporting risk | Shipment event and reconciliation fixtures | Financial correctness is sensitive here |
| Invoice item | Postback/invoice workflow | Queue processor / invoice generation | App database | Generate local invoice rows only | Limited until downstream consumer is known | High financial/reporting risk | Historical invoice/postback fixtures | Needs confirmation against any external accounting source |
| Postback file | Postback generation flow | App | App database + S3/object storage | Write to local object storage only | Yes, if output path is isolated | High if writing production object storage or notifying downstream consumers | Historical postback output fixtures | Lifecycle and retention should be clarified |
| Return record | Returns workflow | App | App database | Later local workflow slice | Yes | Medium | Return samples, when available | Not in top 5 pack, but still important later |

## Highest-Risk Source-of-Record Questions

1. When SiteFlow status conflicts with local sales order status, which one wins and when?
2. Is shipping truth owned by the webhook payload, the shipment table, or later reconciliation jobs?
3. Are invoice items authoritative in this app, or are they a derived export for another financial process?
4. What production data must remain queryable from the old system during migration?
5. Which records can be shadow-generated safely without causing duplicate side effects?

## Decision Log Items

Each answer should become a dated constraint before the affected slice moves beyond local verification.

| Decision | Needed Before |
|----------|---------------|
| Whether local sales-order state or SiteFlow status wins during each SiteFlow conflict | SiteFlow shadow or cutover work |
| Whether app DB shipment rows, webhook payloads, or reconciliation jobs own final shipping truth | Shipment reconciliation slice |
| Whether manual shipment overrides can supersede external shipment events | Shipment reconciliation slice |
| Whether invoice items are authoritative or a derived export | Invoice/postback slice |
| Which consumers rely on postback files and whether synchronous fallbacks should remain | Invoice/postback slice |
