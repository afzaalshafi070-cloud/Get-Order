# Get Order: Feature Readiness Matrix and Improvement Roadmap

Last reviewed: 27 December 2026

This document separates implemented capabilities from verified hardware behavior and features that are not yet present. It is intended for buyer due diligence. It does not claim parity with larger restaurant-management platforms.

## Verified capability position

| Area | Current implementation | Evidence / limitation |
|---|---|---|
| Multi-restaurant architecture | Implemented | Restaurant sessions, tenant-scoped data access and RLS are present. Prior isolation checks were reported successful; this is not an independent security certification. |
| QR ordering | Implemented | Dine-in/table, takeaway and delivery flows exist. Customer ordering does not require a customer-created password account. |
| Counter operations | Implemented | Realtime orders, order acceptance, cooking/served states, payment review, service requests and shift recovery are present. Owner-reported manual tests passed. |
| Rider / delivery | Implemented | Rider duty controls, delivery acceptance and customer PIN completion are present. Owner-reported manual tests passed. |
| Kitchen display system (KDS) | First-stage dedicated Kitchen View implemented and merged into production (PR #38); owner confirmed the live production Kitchen tab works correctly | Separate Kitchen navigation screen with realtime new / preparing / served queues, item quantities, notes, elapsed time and existing accept/serve transitions. Live production check was confirmed by the owner on 27 December 2026. No kitchen-station routing, course management, partial-item completion or dedicated bump workflow. |
| KOT / bill printing | Browser print workflow implemented | Printable KOT and bill layouts, 80mm default width, print CSS and source-level regression checks exist. Physical printer, browser and device compatibility has not been independently validated. Do not describe this as certified plug-and-play thermal printer support. |
| Payment collection | Staff-operated verification | QR payment claims and counter confirmation/rejection workflows exist. Get Order is not itself a bank, wallet or payment processor and does not provide a fully automated payment gateway integration. |
| Subscription billing | Manual / assisted workflow | Plans and subscription administration exist. Automated recurring card charging and payment-provider subscription webhooks are not currently established as a production capability. |
| Inventory / costing | Basic modules implemented | Raw materials, stock entries, purchases, weighted average cost, recipes, COGS, overheads and waste-related screens/SQL are present. This is not a complete procurement, supplier, batch/expiry or enterprise inventory suite. |
| Loyalty / membership | Not implemented as a complete module | Do not claim points, rewards, memberships or loyalty automation. |
| Languages / RTL | Partial multilingual support | Translation files and RTL support exist, but coverage and quality vary by screen and language. Do not claim 70+ fully supported languages. |
| Staff roles / permissions | Session-based staff access | Staff login and session controls exist. Do not claim enterprise-grade configurable role/permission matrices without further implementation and testing. |
| Documentation / handover | Buyer guide and technical notes exist | Handover checklist and setup documents exist. A full independent technical audit, formal SLA and comprehensive 66-page operator manual are not included. |

## What the remaining KDS gap actually means

The first-stage Kitchen View is merged into production and owner-confirmed working on 27 December 2026. It adds a dedicated kitchen-focused screen over the existing live order feed and order lifecycle. This is useful for a small restaurant, but it is not equivalent to a full station-routed kitchen display product. A meaningful KDS upgrade should be scoped separately and should include:

1. A dedicated kitchen-focused screen, separate from payment and front-counter controls.
2. Clear new / preparing / ready queues with elapsed-time indicators.
3. Large touch-friendly actions and an audible new-ticket alert.
4. Safe reuse of the existing order status transitions, without introducing a competing status model.
5. Optional station routing only after the menu and order data model can support it safely.
6. Realtime reconnect and duplicate-event handling tests.

The first-stage Kitchen View is deployed on the Cloudflare Pages production site and was confirmed working by the owner. It reuses the existing realtime order feed and pending → cooking → served transitions, with no schema change. Station routing, partial-item completion, kitchen bump controls and multi-screen kitchen coordination remain later phases.

## Printing status

Get Order already includes:
- Printable Kitchen Order Ticket (KOT) without prices.
- Printable customer bill with item prices, tax and delivery charge where applicable.
- An 80mm default ticket layout and print-specific CSS.
- A source-level print regression script at scripts/check-print-output.mjs.

Still unverified:
- Actual printing on named 58mm and 80mm printer models.
- Android Chrome print behavior and vendor-specific Bluetooth/Wi-Fi printer apps.
- Automatic silent printing or direct ESC/POS device integration.

A buyer should test their exact printer, device and browser before relying on printing in a live restaurant.

## Recommended implementation order

### Phase 1: Safe operational improvements
- First-stage Kitchen View is live on Cloudflare Pages production and owner-confirmed working.
- Verify physical kitchen-device workflow and connection recovery during restaurant pilot use.
- Keep KOT/bill print layout and complete a practical hardware acceptance checklist.
- Do not change the locked customer portal design.

### Phase 2: Operational depth
- Add optional kitchen stations and item routing only after a schema and migration review.
- Improve stock usage reconciliation against completed orders, with explicit safeguards against duplicate deductions.
- Add export/backup and restore documentation and verify the process in an isolated environment.

### Phase 3: Commercial integrations
- Evaluate a supported payment provider and recurring subscription billing only after fees, country availability, webhook security and ongoing costs are confirmed.
- Add loyalty only if target restaurants demonstrate demand.

## Release and buyer disclosure

- This is a pre-revenue product unless independently verified customer revenue is supplied.
- Asking prices of other listings are not proof of completed sale values.
- Owner-reported tests are not independent QA or penetration testing.
- No paid service, provider migration, recurring subscription or production database migration should be introduced without the owner's explicit approval.
- Preserve current customer portal visuals and existing QR compatibility during all enhancements.


## Live security-advisor snapshot (27 December 2026)

A fresh Supabase Security Advisor read returned the following findings. These are lint/advisor observations, not proof of an exploitable vulnerability. Each needs context-aware review:

- 11 tables have RLS enabled with no policies. The previous policy inventory indicates these are intentionally inaccessible via client roles; keep them deny-by-default unless a documented client use case requires access.
- 3 anonymous-callable SECURITY DEFINER functions: `get_platform_branding()`, `get_subscription_price_info()` and `rider_public_brand(text)`. The first two return public-facing branding/pricing data. `rider_public_brand(text)` returns only a selected public brand payload after calling a private helper; its helper `rider_brand_session(text)` itself is not executable by anon/authenticated/PUBLIC. Keep this narrowly scoped and review output fields whenever changed.
- 133 authenticated-callable SECURITY DEFINER findings were reported. The count is not a vulnerability count: many administrative RPCs validate an admin key or session in their function body. Continue reviewing each exposed RPC and avoid broad blanket grants.
- Anonymous-sign-in policy warnings are expected in parts of this product's anonymous customer/staff workflow. They still require table-by-table authorization review; the advisor label alone does not establish a bypass.
- Leaked-password protection is disabled in Supabase Auth. This is an account-level hardening improvement to consider, but changing it may affect authentication behavior and should be separately reviewed before enabling.

### Targeted repository secret-pattern search

A GitHub code search on the default branch found no matches for common live-key prefixes `sk_live_`, `sb_secret_` or `ghp_`. Searches for `SUPABASE_SERVICE_ROLE_KEY` and `BEGIN PRIVATE KEY` matched the existing security work-log documentation, not a confirmed credential. This is a limited pattern search, not a full secret scan, and does not prove that no secret exists in repository history, other branches, build logs or external systems.

### Security changes deliberately not made

- No function grants, RLS policies, Auth settings or production database objects were changed during this review.
- In particular, `rider_public_brand(text)` was not modified because its anonymous rider-brand lookup is part of the public rider experience; changing its ACL without a complete client-flow test could break that workflow.
- A two-restaurant cross-tenant penetration test and a backup/restore drill remain outstanding. They require isolated test data and a verified restore target; production data was not modified.

## Source locations

- Kitchen/order workflow: src/pages/CounterDashboard.jsx, src/components/OrderCard.jsx, src/hooks/useRealtimeOrders.js
- KOT and bill: src/components/PrintableTicket.jsx, scripts/check-print-output.mjs
- Costing and inventory: src/components/CostingCenter.jsx, src/components/RawMaterials.jsx, src/components/RecipeBuilder.jsx, supabase/COSTING_AND_INVENTORY_MIGRATION.sql
- Buyer transfer notes: docs/BUYER_HANDOVER.md
