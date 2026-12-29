# International database migration plan — Phase A2

Date: 2026-12-24
Branch: international-readiness-audit
Status: design only. No SQL migration has been applied to production.

## Decision from live schema inspection

Use `public.restaurant_plans` as the authoritative tenant configuration table for the current deployed product.

Reason:
- `restaurant_plans` has 2 live tenant rows.
- `restaurants` has 0 rows and is not populated in the current deployment.
- `sessions.restaurant_id` maps to `restaurant_plans.restaurant_id` for all 15 observed sessions.
- All 91 orders with a valid session map through `orders.session_id -> sessions.id -> sessions.restaurant_id -> restaurant_plans.restaurant_id`.
- All 28 order-payment rows map through the same session-to-tenant relationship.
- Existing orders have nullable `orders.restaurant_id`, and all 99 currently stored orders have it null. Do not use that column as the tenant lookup key.

The existing platform `app_settings.currency` remains a platform/subscription setting. It must not be reused as restaurant customer-order currency.

## Proposed additive schema (not yet executable)

Add to `restaurant_plans`:
- `currency_code text not null default 'PKR'`
- `country_code text not null default 'PK'`
- `locale text not null default 'en-PK'`
- `time_zone text not null default 'Asia/Karachi'`

Add to `orders`:
- `currency_code text not null default 'PKR'`

Add to `order_payments`:
- `currency_code text not null default 'PKR'`

Use validation constraints for ISO 4217 currency codes and ISO 3166-1 alpha-2 country codes. Locale and time-zone values need validation against supported application configuration, not an over-restrictive hard-coded list that blocks future markets.

Do not add a second independently editable currency field to the empty `restaurants` table. Do not alter subscription payment currency fields; they already preserve locked platform subscription currency.

## Snapshot rules

1. Every new order creation path must resolve `sessions.restaurant_id` to `restaurant_plans.restaurant_id` and write that tenant's `currency_code` into `orders.currency_code`.
2. The active order path is `place_customer_order(...)`, called by `place_customer_order_with_location(...)`.
3. The legacy `customer_place_order(...)` path also writes orders. Before migration, confirm its current grants/callers. If still callable, preserve it and make it snapshot currency too; do not silently break legacy QR ordering.
4. Staff/counter order creation paths must be enumerated in frontend and SQL before migration. Any direct insert path must be covered.
5. `customer_begin_online_payment(...)` should copy `orders.currency_code` to `order_payments.currency_code`, rather than re-reading a tenant's current currency later.
6. Any payment-method re-selection/update must preserve the original payment currency snapshot.
7. Existing order/payment amounts are historical values. Never recalculate them when tenant currency changes.

## Historical data handling

- Current stored `payment_records` and `subscription_payment_requests` show no non-PKR currency values.
- The live platform currently uses PKR. Backfilling existing order and order-payment currency snapshots to PKR is the intended default only after a final owner confirmation that all historical orders were indeed PKR-denominated.
- 91 orders have valid session-to-tenant links. 8 orders have no matching session row. Their currency may still be set to PKR only if historical PKR use is confirmed; do not fabricate tenant ownership for those 8 rows.
- 28 order-payment rows have valid session-to-tenant links. Verify their linked order rows and amount consistency before any backfill.
- Migration must be additive, transactional, and reversible where practical. Do not update amounts, order statuses, payment statuses, session secrets, or tenant identifiers.

## RLS, functions, and compatibility

RLS is enabled on `restaurant_plans`, `sessions`, `orders`, `order_payments`, and the relevant payment tables. RLS is not forced. A migration must not weaken existing policies.

Before writing the SQL migration:
- Capture the exact current definitions and execute grants for every affected RPC.
- Enumerate every insert into `orders` and `order_payments`, including direct frontend inserts and triggers.
- Review all functions that return the composite `orders` row. Adding a column changes the composite row shape and can affect RPC payloads/clients.
- Preserve function signatures and JSON response keys unless a tested versioned change is required.
- Test RLS behavior for anonymous customer, authenticated staff, admin, and service-role flows.
- Test both current and legacy QR flows.
- Test counter order creation, delivery, payment claim/review, receipts, reports, and PDF output.

## Deployment sequence

1. Build the migration and function replacements on the feature branch only.
2. Run schema validation against a disposable Supabase database or isolated test project. Do not use production for destructive/experimental tests.
3. Run unit tests, full app build, release checks, and SQL/RPC regression tests.
4. Review the generated SQL diff and ensure no drop/recreate of unrelated policies or functions.
5. Obtain explicit approval before applying the migration to production.
6. Deploy the compatible frontend only after the database migration is verified, then smoke-test the existing PKR workflow.
7. Only after this foundation is stable should the product expose tenant country/currency settings or add country-specific payment gateways and tax rules.

## Current blockers / decisions

- Owner confirmation required before labeling all 99 historical orders as PKR.
- Launch country is not selected. UAE was previously discussed as a possible first market, not a confirmed decision.
- Payment provider, tax, legal/privacy, and merchant eligibility decisions are country-dependent and remain out of scope.
- No production DDL, data updates, function replacements, or deployment are authorized by this planning document.

## Current production findings (read-only)

- 2 `restaurant_plans` rows; 0 `restaurants` rows.
- 15 sessions, all 15 linked to a tenant plan.
- 99 orders: 91 linked through sessions, 8 have no matching session.
- 28 order-payment rows: all 28 have a matching session and tenant plan.
- 0 non-PKR values in existing subscription/payment record currency fields.
- RLS enabled on the relevant tenant, session, order, and payment tables.


## Frontend and test-path confirmation

Current `src/pages/CustomerPortal.jsx` uses RPC calls, not a direct browser insert:
- `place_customer_order_with_location` creates the order.
- `customer_begin_online_payment` creates the online payment row.
- The customer portal does not call the legacy `customer_place_order` function.

The legacy SQL function may still have database execute grants or external callers, so its existence and permissions must be checked before any retirement decision.

The existing SQL payment regression fixture directly inserts rows into `orders` for legacy and security tests. Keeping a safe `DEFAULT 'PKR'` on the new snapshot column preserves those fixtures and any supported internal insert callers during rollout. Do not make the new column required without a default.

The current customer portal visibly renders the total with a hard-coded PKR prefix in the order-history view. This is a future formatting callsite, but it must only be wired after tenant currency is available on the returned order row. Preserve all markup and styling because the customer portal design is locked.


## Live execute-grant verification

Read-only ACL inspection of the live database found:
- `place_customer_order(...)`: executable by `authenticated` and `service_role`; this is the active order-creation function called by the location-aware wrapper.
- `customer_place_order(...)`: executable by `service_role` only, not `authenticated`; the current frontend does not call it. Preserve compatibility unless its service-role callers are proven absent.
- `customer_begin_online_payment(...)`: executable by `authenticated` and `service_role`; this is the live order-payment insert path.
- `customer_rate_rider(...)` appeared in a broad text scan because its body mentions the orders table, but it is not an order-creation path. Do not modify it for currency snapshots.

The migration should replace only the necessary order/payment RPC bodies, preserving signatures, ACLs, security-definer settings, and search_path. Re-check grants after replacement.
