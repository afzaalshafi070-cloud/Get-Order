# Get Order: Buyer Handover and Release Notes

Last verified: 27 December 2026

## Product overview

Get Order is a multi-restaurant QR ordering system with customer ordering, Counter Dashboard, Rider Portal and platform admin functions. It supports dine-in/table, takeaway and delivery workflows.

## Live deployment snapshot

- Primary production site: https://get-order.pages.dev
- Legacy QR-compatible site: https://table-order-984.pages.dev
- Cloudflare Pages project: `get-order`
- GitHub repository: `afzaalshafi070-cloud/Get-Order`
- Production branch: `main`
- Supabase project reference: `vawynibsdxjppcaibdvo`
- Verified application commit: `cb1d46b0679590fca76881a5b2c32aeaa27a68c6`
- Cloudflare production deployment: `de619c89-2b76-49bd-b59c-a429ebdd544c`
- Application build and deploy stages: successful

The Kitchen View is included in this production commit. The owner confirmed the live Kitchen tab is working on 27 December 2026. The older `table-order-984.pages.dev` address remains available for QR compatibility. Do not remove or redirect it without a QR migration plan.

## Verified release checks

The GitHub Actions release run associated with the release commit completed successfully:
- `payment-sql-regression`: passed, including payment and delivery regression suite against an isolated PostgreSQL test database.
- `release-check`: passed, including i18n tests, print-output check, release i18n audit and Vite production build.

Cloudflare Pages reported successful queue, initialization, clone, build and deploy stages for the application deployment above. A later documentation-only commit is being published separately; it does not change application behavior.

## User-reported manual tests

The owner manually tested and reported these flows working:
- Customer ordering and Counter Dashboard order handling.
- Live Kitchen View: production Kitchen tab opened and confirmed working by the owner on 27 December 2026.
- Advance QR payment and Counter payment verification.
- Pay-after-meal: customer requests bill, Counter receives the bill alert, and staff records cash/QR payment.
- Rider shift on/off, accepting delivery and completing delivery with customer PIN.
- Counter session recovery after backgrounding and refreshing.
- Waiter, Water and Bill service requests appearing in Counter Dashboard and being cleared by staff.
- Payment rejection reason displayed to the customer.

These are owner-reported manual tests, not an independent external penetration test or formal certification.

## Database security snapshot

- 49/49 tables in the public schema have RLS enabled.
- Core order, menu, customer-access, rider-access, payment and alert policies were inspected.
- Sensitive administrative tables have explicit deny-all policies for direct anon/authenticated table access and are accessed through controlled RPC paths.
- The bill-request RPCs are SECURITY DEFINER with fixed search paths, require the authenticated customer session/table/order relationship, are rate-limited, and do not grant EXECUTE to the `anon` role.
- Payment marking and review RPCs require authenticated staff execution and validate the staff session/order ownership.
- Two anon-callable SECURITY DEFINER functions were reviewed:
  - `get_subscription_price_info()` returns configured subscription pricing/currency.
  - `rider_public_brand(text)` returns limited public restaurant branding (name, logo and theme) from an active rider brand session.
  Their anonymous execution is intentional for the current public-facing flows. Reassess if those flows change.

### Remaining security caveats

Supabase Security Advisor still reports warnings. They are not all confirmed vulnerabilities:
- Anonymous-access policy warnings are expected in part because the application uses Supabase anonymous sign-ins, whose JWTs operate under the `authenticated` role. Policies must be judged by their actual predicates and session ownership checks, not removed wholesale.
- Supabase reports many authenticated-callable SECURITY DEFINER functions. This is a broad lint category; each exposed RPC must continue to enforce its own staff/customer/admin authorization. A warning is not proof that every function is exploitable.
- Leaked-password protection is disabled. Supabase documentation says this feature is available on Pro plan and above. Do not upgrade or incur recurring charges without the owner's explicit approval.
- This review is a configuration and code-path inspection, not a formal penetration test, independent security audit, compliance certification or guarantee against vulnerabilities.

## Buyer transfer checklist

Before money and ownership are exchanged, both parties should verify:
1. Buyer receives repository ownership/admin access and can clone/build the exact release commit.
2. Buyer receives Cloudflare account/project control and confirms the production domain and deployment pipeline.
3. Buyer receives Supabase project ownership/control, database access, Storage buckets and Auth configuration.
4. Buyer securely receives the required environment/configuration values outside GitHub and rotates privileged credentials after transfer.
5. Buyer verifies payment accounts, QR images, restaurant data, admin access and any active subscription/payment obligations.
6. Buyer confirms domain registration, DNS, renewal responsibility and transferability (if a custom domain is purchased separately).
7. Both parties agree in writing what historical data, customer data, support, bug fixes, documentation and post-sale assistance are included.
8. Buyer performs an acceptance test on a separate test restaurant before using the system for live transactions.

## Important operational cautions

- Do not commit service-role/secret keys, database passwords, admin keys or rider/staff credentials.
- Do not apply old SQL patch files directly to production. Check migration history, review prerequisites, test in isolation and verify after applying.
- Do not change the customer portal visual design or QR URL format as part of routine maintenance.
- Cash collection and QR payment verification are staff-operated workflows. This product does not itself act as a bank, wallet or payment processor.
- Thermal printer compatibility has not been independently tested on every printer model/browser/device combination.
- The current release has no formal uptime SLA, independent penetration-test report or compliance certification.

## Current status

The tested release is deployed and the automated release suite passed. Owner-reported key workflows passed manual testing. It is suitable for a controlled buyer demonstration and acceptance test, but it should not be represented as independently security-certified or guaranteed defect-free.
