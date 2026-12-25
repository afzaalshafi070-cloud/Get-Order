# Get Order — International Buyer Readiness Pack
Prepared: 26 December 2026
Product: Get Order
Live demo: https://table-order-984.pages.dev
Repository: https://github.com/afzaalshafi070-cloud/Table-Order

## 1. Technical review snapshot

Get Order is an existing, deployed multi-restaurant QR ordering application built with React 18, Vite, React Router and Supabase (Postgres, Auth, RLS, RPC and Realtime), hosted on Cloudflare Pages.

Verified release references recorded in the existing handover:
- Production branch: main
- Release commit: 8887e2a524e36071e488f1c3fb6c64e83db3455a
- Cloudflare deployment: fd14e43f-58b3-4b40-88f8-c973e3553957

Automated release checks previously passed, including payment SQL regression, i18n checks, print-output check and production build. Owner-reported manual tests cover customer ordering, counter operations, advance QR verification, dine-in pay-after-meal, rider duty/delivery PIN and service requests.

This is a code/configuration and release-record review, not an independent penetration test, formal security audit, load test, compliance assessment or defect-free guarantee.

## 2. Current Supabase Security Advisor snapshot (26 Dec 2026)

The current project issue scan completed for security, performance and health checks. It returned these security warning groups:
- 2 anonymous-callable SECURITY DEFINER functions: get_subscription_price_info() and rider_public_brand(text). These were previously documented as intentional public-facing functions; their exact output and authorization assumptions should be rechecked before any change.
- Anonymous-access policy warnings across 28 resources. The application intentionally uses Supabase anonymous sign-in, whose sessions operate with the authenticated database role. These warnings must be reviewed against each policy predicate and session ownership model. Do not remove policies wholesale.
- The live public-schema catalog snapshot now reports 205 functions, of which 197 are SECURITY DEFINER; 50 public-schema policies; 15 triggers; zero ordinary public-schema views; 49 tables with RLS enabled and zero public tables with RLS disabled. These are inventory counts, not security scores.
- The Advisor's authenticated-callable SECURITY DEFINER warning count is a broad lint category, not proof that every function is exploitable. Each exposed RPC needs authorization checks, safe search_path, input validation and least-privilege EXECUTE grants.
- Leaked-password protection is disabled. The existing project plan may not include this feature. Do not upgrade or incur charges without explicit owner approval.

### Targeted verification completed

Read-only inspection of live PostgreSQL function definitions, execution privileges and search-path settings was performed. No production SQL or permission changes were made.

- `get_subscription_price_info()`: EXECUTE is available to `anon` and `authenticated`, but not PUBLIC. Its inspected body returns configured subscription price/currency values from `app_settings`; no admin key, payment credential or customer record is returned. This appears consistent with a public pricing display. Keep public access only if the customer-facing pricing UI still requires it.
- `rider_public_brand(text)`: EXECUTE is available to PUBLIC, `anon` and `authenticated`. Its inspected body calls `rider_brand_session(text)`, which is not executable by those roles directly, selects only an active session for the supplied restaurant, and returns restaurant ID/name, logo URL and theme. This appears intended for rider branding. The PUBLIC grant is broader than necessary; a future controlled migration should revoke PUBLIC explicitly while retaining only the required roles after confirming app call paths.
- `_payment_staff_restaurant_ids()`: EXECUTE is granted to `authenticated` and `service_role`, not `anon` or PUBLIC. Its body derives restaurant IDs from `staff_access` rows matching `auth.uid()`, which is a user-scoped predicate.
- `staff_review_payment(...)`: the inspected body validates the staff session through `assert_staff_for_session`, confirms the order belongs to the same restaurant, checks payment state, and records verification/rejection. EXECUTE is granted to `authenticated` and `service_role`, not `anon` or PUBLIC.
- `customer_begin_online_payment(...)`: the inspected body validates the customer session/table/order relationship, locks the order, checks restaurant payment method ownership and prevents payment of cancelled/completed delivery orders. EXECUTE is granted to `authenticated` and `service_role`, not `anon` or PUBLIC.
- `admin_change_key(...)` and both currently present `admin_create_restaurant(...)` overloads require `_admin_assert(p_admin_key)` in their inspected bodies. EXECUTE is granted to `authenticated` and `service_role`, not `anon` or PUBLIC. The admin assertion checks the stored admin key and applies UID/IP rate-limit checks.
- The inspected privileged functions set explicit search paths including `pg_temp`; no missing search_path was observed in these selected functions.

### Targeted review outcome and remaining scope

The selected functions did not show an obvious unauthenticated route to admin operations or payment verification in the inspected definitions. This is a limited sample, not proof that all 132 SECURITY DEFINER warnings are safe. The remaining work for a full technical audit is to inspect every exposed RPC, all RLS policy predicates, views, triggers, storage policies, Edge Functions and cross-tenant adversarial test cases.

Recommended low-risk follow-up: review why `rider_public_brand(text)` has a PUBLIC grant, confirm the frontend only needs `anon`/authenticated execution, then prepare and regression-test a migration to revoke PUBLIC only. Do not change grants in production until that call-path check and test are complete.

No production database changes were made during this scan. No warning was automatically dismissed or “fixed”. Anonymous-access policy warnings must not be “fixed” by removing policies wholesale because the app intentionally uses Supabase anonymous sign-in.

## 3. Asset inventory and transfer scope

### Assets currently evidenced
- Application source repository: afzaalshafi070-cloud/Table-Order (historical repository name).
- Production frontend: https://table-order-984.pages.dev
- Cloudflare Pages project: table-order.
- Supabase project reference: vawynibsdxjppcaibdvo.
- Existing buyer handover/release documentation: docs/BUYER_HANDOVER.md.
- Product functionality: customer QR ordering, dine-in/table, takeaway, delivery, Counter Dashboard, Rider Portal and platform Admin Panel.
- Payment workflows: configured advance QR payment review and dine-in pay-after-meal bill/payment recording.

### Transfer must be verified and itemized at closing
- GitHub repository ownership/admin control.
- Cloudflare account/project and deployment control.
- Supabase project ownership/control, database, Auth configuration and Storage.
- Domain registration/DNS only if separately owned and explicitly included.
- Brand/logo and other design/source assets only where seller owns transferable rights.
- Environment/configuration values transferred securely, then privileged credentials rotated.
- Any third-party accounts, fonts, libraries, images, licenses or subscriptions and their transferability.

### Explicit exclusions unless separately agreed
- Paying customers, recurring revenue, customer contracts or guaranteed income (the product is pre-revenue; no verified paying customers or MRR are represented).
- Formal security certification, penetration-test report, uptime SLA or load-test certification.
- Third-party services/accounts that cannot legally or technically be transferred.
- Post-sale maintenance, hosting costs, new features and support beyond the written transition period.

## 4. Draft asset purchase terms — discussion template only

This section is a commercial discussion template, not legal advice or a jurisdiction-specific contract. Have a qualified lawyer review and finalize it before signing.

**Seller:** [Full legal name and address]
**Buyer:** [Full legal name/company and address]
**Effective date:** [Date]
**Asset:** Get Order restaurant QR ordering software and only the assets expressly listed in the attached final inventory.
**Purchase price:** USD 2,000 (negotiable only by written agreement signed by both parties).
**Payment:** Cleared funds through an agreed bank transfer or regulated escrow arrangement. No transfer of repository ownership, production control, database access or privileged credentials before the agreed payment is irrevocably cleared and the agreement is signed.
**Transfer:** After payment clearance, seller transfers only the listed assets using provider-supported ownership-transfer processes. Both parties record completion in a signed transfer checklist.
**Acceptance:** Buyer receives a defined inspection/demo period before signing. Any acceptance criteria, defects, included fixes and transition assistance must be written down.
**Pre-revenue disclosure:** Buyer acknowledges the software has no verified paying customers or recurring revenue and that no future sales, profit, uptime or fitness for a specific purpose are guaranteed except as expressly written.
**Third-party services:** Provider terms, account eligibility, licenses, fees and transfer restrictions continue to apply. Seller does not promise that a third-party account can be transferred if the provider prohibits it.
**Data and privacy:** Parties agree what data is included, what must be deleted or retained, and how personal data is handled in compliance with applicable law.
**Support period:** [Specify dates, hours and scope, or state none.]
**Signatures:** [Seller] / [Buyer] / [Date]

## 5. International buyer pitch

**Get Order — Complete Restaurant QR Ordering & Operations Platform**

Get Order is a deployed, multi-restaurant ordering platform designed to help restaurants handle QR-based customer ordering and day-to-day order operations. It supports dine-in/table, takeaway and delivery workflows, with separate customer, counter, rider and platform-admin experiences.

Key capabilities:
- QR-based ordering without requiring customers to create password accounts.
- Counter Dashboard for orders, menu, table billing and payment review.
- Rider Portal with duty controls and customer delivery PIN verification.
- Advance QR payment review and dine-in pay-after-meal workflow.
- Restaurant service requests such as waiter, water and bill.
- React/Vite frontend, Supabase backend and Cloudflare Pages deployment.

Live demo: https://table-order-984.pages.dev
Source repository and technical handover are available for buyer due diligence after appropriate access and confidentiality arrangements.

**Commercial status:** Pre-revenue software asset. No verified paying customers or recurring revenue are represented. Buyer should independently inspect the demo, source, infrastructure and security posture.

**Indicative asking price:** USD 2,000, subject to negotiation and final asset scope.

## 6. Buyer due-diligence checklist

- Test all agreed workflows on a separate test restaurant.
- Inspect source code, dependency licenses and build process.
- Review database schema, RLS policies, exposed RPC grants and Edge Functions.
- Verify secrets are not committed and plan secure rotation.
- Confirm ownership/transferability of GitHub, Cloudflare, Supabase and any domain.
- Confirm what data and third-party services are included.
- Sign the final asset purchase agreement and transfer checklist.
- Complete payment through the agreed protected method before control transfer.

## 7. Readiness verdict

Suitable for controlled buyer demonstrations and structured due diligence. Not represented as independently security-certified, penetration-tested, load-certified or revenue-generating. The largest commercial limitation is the absence of verified paying customers and recurring revenue. The remaining technical audit scope is the full exposed-RPC/RLS/view/trigger/storage/Edge Function review and cross-tenant adversarial testing.
