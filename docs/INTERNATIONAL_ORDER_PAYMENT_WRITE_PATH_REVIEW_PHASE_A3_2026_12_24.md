# International Currency Phase A3: Order and Payment Write-Path Review

Date: 2026-12-24  
Branch: international-readiness-audit  
Status: source and live-database review in progress; no production changes

## Confirmed live order creation paths

1. `place_customer_order(uuid,text,jsonb,text,text,text,text,text,text)`
   - Current active customer order creator.
   - `SECURITY DEFINER`, search_path is `public, extensions, pg_temp`.
   - Returns the composite `orders` row.
   - Inserts into `orders` using `session_id`; the authoritative tenant is available from the validated `sessions` row.
   - Executable by authenticated and service_role.
   - Delivery dispatch occurs after insertion and the returned row is re-read.

2. `place_customer_order_with_location(uuid,text,jsonb,text,text,text,text,text,text,double precision,double precision)`
   - Current CustomerPortal.jsx caller.
   - Calls `place_customer_order`, optionally updates coordinates, and returns the composite `orders` row.
   - Preserve its exact signature, security-definer status, search_path, grants, and result shape.

3. `customer_place_order(text,text,text,jsonb,text,text,text,text,text,text)`
   - Legacy QR-session creator.
   - Inserts into `orders` using a validated `sessions` row.
   - Returns the composite `orders` row.
   - Current catalog grants show service_role only (plus owner/admin roles); no authenticated grant.
   - Preserve until every service-role caller and operational dependency is conclusively ruled out.

4. `customer_rate_rider(uuid,integer)` was a false positive in the broad writer scan. It inserts into `rider_ratings` and updates an existing order; it does not create orders.

## Confirmed live payment creation path

- `customer_begin_online_payment(uuid,text,uuid,uuid)`
  - Validates customer session, order and enabled payment method.
  - Creates or updates `order_payments`.
  - On creation, tenant and session are derived from the validated session, while amount comes from the validated order.
  - Existing rows can be reused after a rejected attempt. Currency snapshot logic must not overwrite a pre-existing historical snapshot from a subsequently edited tenant setting.
  - `SECURITY DEFINER`, search_path `public, pg_temp`; preserve grants and return JSON keys.

## Frontend source review

- `src/pages/CustomerPortal.jsx` calls `place_customer_order_with_location`; it does not directly insert orders.
- `src/pages/CounterDashboard.jsx` contains order status/payment timestamp updates, not direct order inserts in the inspected matches.
- `src/pages/AdminPanel.jsx` has no direct order insert in the inspected matches.
- `src/components/OrderCard.jsx` and `src/components/CounterPaymentQueue.jsx` have no direct order insert in the inspected matches.
- `supabase/schema.sql` includes an order-creation function definition that is not necessarily the current live definition. Live catalog definitions take precedence for migration design.

## Trigger review

Live BEFORE INSERT triggers on `orders`:
- `trg_orders_delivery_verification`
- `trg_orders_rate_limit`
- `trg_orders_stock_insert`

Other order triggers are UPDATE or AFTER UPDATE triggers. No order-currency trigger should be added without checking ordering and side effects against these existing triggers.

## Important migration design implications

- Additive currency columns with DEFAULT 'PKR' preserve existing direct SQL fixtures and legacy inserts.
- Tenant currency must be copied from `restaurant_plans` using the validated session's `restaurant_id` at order creation.
- Payment currency must be copied from the order's immutable snapshot, not from the tenant's current setting.
- The three order creation functions return composite `orders` rows. Adding a column changes the composite row shape. Although PostgreSQL's `%rowtype` adapts, every caller, wrapper, RPC serialization consumer and dependent function must be checked before applying DDL.
- Do not change the functions by blind string replacement. Reconstruct full definitions from the live catalog and compare each proposed definition byte-for-byte for all unrelated logic.
- Existing historical orders: 99 total, 91 linked through sessions to tenant plans, 8 without a matching session. Do not infer tenant ownership for the 8 orphans.
- Existing payments: 28, all link through sessions to tenant plans.
- Existing payment and subscription currency fields are separate from restaurant order currency and must remain separate.

## Current safety decision

No production DDL, data backfill, function replacement, ACL change, RLS change or deployment has been performed. This is deliberate. The live function definitions and principal frontend callers are now confirmed, but the repository-wide SQL writer inventory, all RPC dependents, and an isolated full-database regression run still need completion before an executable migration is safe.

## Next gates before Phase A2 migration is executable

1. Complete repository-wide SQL inventory of every order/payment insert, including test fixtures and historical patch scripts.
2. Compare live function definitions with repository schema/migration copies and enumerate all callers of each affected RPC.
3. Inspect all views, generated API types, functions and policies that depend on the composite `orders` row.
4. Build a disposable database from the actual project schema and run existing SQL regression tests.
5. Draft additive migration and updated function bodies on this feature branch only; do not apply to production.
6. Confirm with the owner whether all historical orders should remain PKR before any backfill. No country/market selection is required yet.
