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
