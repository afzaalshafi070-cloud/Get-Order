# Get Order: International Readiness Audit
Date: 2026-12-24
Base branch: main
Audit branch: international-readiness-audit

## Scope and safety
This is a read-only product and schema audit plus a release roadmap. No production database schema, customer data, customer portal UI, or live deployment was changed. The customer portal design remains locked.

## What is already present
- 26 language codes are registered, including English, Urdu, Arabic, Spanish, French, German, Dutch, Chinese, Japanese, Korean and others.
- The existing release audit reports 302/302 core translation keys across all 26 languages.
- App-specific translations are structurally present for 285/286 keys in non-English languages; the missing key is `menu_add`, which falls back to English.
- Translation tests and a release audit script exist.
- Restaurant ordering, counter, rider and admin workflows already form a substantial product foundation.
- Payment-related tables include currency fields for subscription/payment records.

## Verified international blockers
1. **Currency is not tenant-ready.**
   - The current platform setting contains a single global `currency` value (currently PKR).
   - The `restaurants` table has no `currency_code` column.
   - The `orders` table has no currency snapshot column.
   - Multiple customer, counter, receipt, tax, report and PDF components contain hard-coded PKR labels.
   - Changing the global currency setting would therefore be unsafe for a multi-country product and could mislabel existing restaurant prices. Do not change it as a shortcut.

2. **International payments are not integrated.**
   - The existing customer online-payment flow is manual QR/transfer verification, not a global card/payment gateway.
   - Stripe/Adyen/PayPal availability, merchant onboarding, webhook verification, refunds and settlement flows have not been implemented or verified.

3. **Locale is not the same as country configuration.**
   - Date formatting is mapped by interface language, not by each restaurant's selected country/time zone.
   - The current default locale is Pakistan-oriented (`en-PK`).
   - Country-specific phone validation, address formats, tax labels/rules and business hours need explicit configuration.

4. **Translation quality is not fully certified.**
   - Structural coverage does not prove native-speaker quality.
   - The existing report itself warns that native review and production/browser/physical-printer checks remain outstanding.

5. **Release verification is incomplete.**
   - The checked-in Phase 8 report records that production build, browser smoke test, authenticated Supabase workflow tests and physical thermal-printer tests were not completed in that environment.
   - Load testing, backup/restore drills, monitoring/incident response and formal privacy/legal review have not been evidenced.

## Safe implementation order
### Phase A: currency foundation (must be designed before UI wiring)
- Introduce per-restaurant ISO 4217 currency code with a backward-compatible default of PKR.
- Snapshot currency code on every new order and payment record so historic records never change meaning when a restaurant changes settings.
- Centralize currency formatting with `Intl.NumberFormat`.
- Migrate customer totals, counter totals, receipts, reports, PDFs, taxes, delivery charges, discounts and subscription displays in small reviewed batches.
- Keep existing PKR behavior as the default and add regression tests before enabling any non-PKR tenant.

### Phase B: country and locale configuration
- Add restaurant country, IANA time zone, locale, phone country code and address format as explicit settings.
- Keep currency, language and time zone independent. A restaurant can serve customers in one language while settling in another currency.
- Add tax configuration as a display/calculation framework only after country-specific rules are reviewed by a qualified local professional.

### Phase C: payment and operational readiness
- Select a payment provider based on the target country and merchant eligibility.
- Implement server-side verified webhooks, idempotency, refunds, disputes and reconciliation. Never trust a browser success redirect as proof of payment.
- Add tenant-isolation tests, security regression tests, load tests, backup/restore drill and monitoring.
- Complete native-speaker review, browser/device QA and physical printer checks.

### Phase D: controlled pilot
- Start with one target country and 2-3 real restaurants.
- Do not advertise global payment or tax compliance until the relevant integrations and reviews are complete.
- Expand country-by-country only after a successful pilot.

## Non-goals for this audit
- No customer portal redesign.
- No change to the current production currency or subscription prices.
- No payment provider selected or connected.
- No production SQL migration applied.
- No production deployment triggered.

## Release decision
Get Order has a meaningful multilingual and multi-tenant foundation, but it is **not yet an international-ready product**. The largest technical blocker is the current single-platform currency model and PKR hard-coding. The safest next implementation is a backward-compatible, per-restaurant currency foundation with historical order currency snapshots, developed and tested before any production rollout.

## Phase A currency call-site inventory (read-only code scan)
The formatter foundation is intentionally not wired into production UI until tenant currency is stored and snapshotted. A source scan found these hard-coded PKR display/configuration call sites that must be migrated in dependency-aware batches, not by a blind global replacement:

- **Customer checkout and menu:** `src/pages/CustomerPortal.jsx`, `src/components/CartModal.jsx`, `src/components/MenuList.jsx`, `src/components/CartBar.jsx`.
- **Counter and payment review:** `src/components/OrderCard.jsx`, `src/components/CounterPaymentQueue.jsx`, `src/components/CustomerPaymentPanel.jsx`, `src/components/SettingsCenter.jsx`.
- **Receipts and reports:** `src/components/PrintableTicket.jsx`, `src/components/EODReport.jsx`, `src/utils/pdf.js`, `src/components/dashboard/ShiftStats.jsx`.
- **Rider and delivery:** `src/pages/RiderApp.jsx`, `src/components/rider/RiderUi.jsx`, `src/pages/BrandDelivery.jsx`, `src/components/DeliveryAreas.jsx`.
- **Admin, plans and business costs:** `src/pages/AdminPanel.jsx`, `src/components/BillingPanel.jsx`, `src/components/UpgradeGate.jsx`, `src/components/TaxSettings.jsx`, `src/components/RawMaterials.jsx`, `src/components/OverheadsManager.jsx`, `src/components/MenuEditor.jsx`, `src/components/PromoSettings.jsx`, `src/pages/LandingPage.jsx`.

Migration boundaries:
1. Customer/order/payment/receipt/rider values must format from the currency snapshot belonging to that order, not the current restaurant setting.
2. Menu, delivery charges, inventory cost and overhead values must format from the owning restaurant's configured currency.
3. Platform subscription prices and admin platform revenue must keep using platform billing currency, not tenant order currency.
4. Demo/marketing examples may remain explicitly PKR-labelled until their copy is intentionally localized.
5. Translation dictionaries containing PKR in examples are not automatically runtime price sources and must be reviewed separately.

No UI call sites were changed in this scan. A blind replacement would be unsafe because these call sites mix tenant money, historical order money, platform subscription money and illustrative copy.

## Phase A1: isolated PostgreSQL regression test
The draft currency snapshot SQL now has a disposable PostgreSQL 17 regression harness in `tests/sql/tenant-currency-snapshots.test.sql`. GitHub Actions starts a fresh PostgreSQL 17 service container, runs the existing app release checks, installs the PostgreSQL client, and applies the exact draft SQL only to that disposable database.

Verified in the successful run for commit `82f885d`:
- Existing tenant, linked order, orphan order and payment rows retain the backward-compatible PKR default when the columns are added.
- New tenant currency (USD in the fixture) overrides any caller-supplied order currency.
- Payment currency is copied from the linked order, not caller input.
- Changing a tenant's default currency affects future orders only; existing order/payment snapshots remain unchanged.
- Order currency and payment currency cannot be edited after creation.
- An order cannot be reassigned to a different session, and a payment cannot be reassigned to a different order.
- Missing tenant currency configuration and missing order snapshots fail closed.
- Malformed currency and country code shapes are rejected.
- The full application `npm run release:check` and the PostgreSQL regression step both passed in the same workflow.

The disposable database is PostgreSQL 17.12; production reports PostgreSQL 17.11.0.003. This is a same-major-version logic test, not a complete production-schema replay.

## Production baseline remains a release blocker
A read-only Supabase catalog check found 33 applied migration-history entries in the live project, but the GitHub repository does not currently contain a `supabase/migrations/` directory. The repo has standalone SQL patch files, not a reproducible migration chain. Therefore this fixture proves the draft SQL behavior against the required table/column contract, but does not prove the complete migration can be replayed alongside every production object. Before any production rollout, the migration baseline must be reconstructed and compared with the live schema, then the draft must be tested against that full disposable baseline.

Additional read-only trigger review:
- `orders` already has delivery verification, rate-limit, stock, protection and timestamp triggers. The new trigger name does not collide with existing names.
- The existing order-protection function checks session/customer/amount/items/delivery/created-at fields and does not reference currency.
- `order_payments` currently has no user-defined triggers.
- No production trigger, function, grant, policy, schema or data was changed by this review.

No Supabase development branch was created because branch compute can incur hourly charges. The test used a temporary GitHub Actions PostgreSQL service container instead.
