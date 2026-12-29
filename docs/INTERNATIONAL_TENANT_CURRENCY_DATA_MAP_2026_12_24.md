# International readiness: tenant configuration and currency data map

Date: 2026-12-24
Branch: international-readiness-audit
Status: discovery only; no production schema changes.

## Important schema correction

The live project has both `public.restaurants` and `public.restaurant_plans`. The active registration and subscription functions use `restaurant_plans`; live order creation resolves restaurant context through `sessions.restaurant_id`. Do not assume that adding configuration only to `restaurants` will configure the active tenant.

Observed live relations:
- `sessions.restaurant_id` is text and identifies the active restaurant for staff/customer workflows.
- `orders.restaurant_id` is nullable text; order rows also retain `session_id`.
- `order_payments.restaurant_id` is required text and has `session_id`.
- `restaurant_plans.restaurant_id` is the active registration/subscription identity.
- `restaurants.id` is text and stores a separate profile/configuration record.
- `payment_accounts.country` exists with default `PK`.
- `payment_records.currency` and `subscription_payment_requests.currency` already exist, both defaulting to `PKR`.
- Subscription requests already snapshot `price_locked` and `currency_locked`.

## Live function paths inspected

### Customer orders

Live write-path scan found three order-writing functions:
- `place_customer_order(...)` inserts orders for the authenticated customer flow and is called by the active location-aware wrapper.
- `customer_place_order(...)` is a legacy QR-secret flow that also inserts orders. It must be checked for current execute grants/callers before retirement or migration treatment.
- `customer_rate_rider(...)` updates an existing order and is not an order-creation path despite matching the SQL insert/update scan.

The active `place_customer_order(...)` inserts into `orders` without an explicit restaurant ID or currency snapshot. The session carries the restaurant ID. The legacy `customer_place_order(...)` inserts into `orders` through a different path and also omits currency. Both paths need a compatibility plan if the legacy function remains callable.

### Order payment creation

`customer_begin_online_payment(...)` is the live payment-row creation path found by the function scan. It inserts `order_payments` with order/session/restaurant, method, amount, and status, but currently no currency snapshot. Re-selecting a payment method updates the existing row and must preserve the same currency snapshot semantics.

`place_customer_order_with_location(uuid,text,jsonb,text,text,text,text,text,text,double precision,double precision)` returns the composite `orders` row. It calls `place_customer_order(...)`, then updates delivery coordinates. The currency snapshot must therefore be assigned in the underlying `place_customer_order` path (or in a carefully tested wrapper) and all other order creation paths must be identified before migration.

### Customer payment claims and staff verification
`staff_review_payment(uuid,text,uuid,text,text)` updates the existing `order_payments` row and returns a delivery PIN when appropriate. Its audit event reads amount/method but currently has no currency argument. Any future currency snapshot must be attached when the payment row is created, not inferred later from a mutable tenant setting.

### Subscription payments
`submit_subscription_payment(...)` obtains the platform subscription currency from `get_subscription_price_info()` and writes both `currency` and `currency_locked` into `subscription_payment_requests`.
`admin_review_payment_request(...)` copies the locked request currency into `payment_records`.
`admin_record_payment(...)` currently writes literal `PKR` to `payment_records`.
`self_register_restaurant(...)` inserts into `restaurant_plans`, not `restaurants`.

## Migration design implications

1. Decide the authoritative tenant configuration record before adding fields. The current schema has two candidate restaurant records and active order flows use `sessions.restaurant_id`.
2. Additive fields should be considered on the authoritative tenant table, with an explicit compatibility/read strategy for the other record. Do not blindly add duplicate, independently editable currency fields.
3. Add `orders.currency_code` and `order_payments.currency_code` snapshots only after every order/payment insert path and any triggers are enumerated.
4. Backfill historical orders and order payments to PKR only after verifying that the existing production dataset was exclusively PKR. Do not infer currency from current app settings.
5. Keep platform subscription pricing separate from restaurant customer-order currency. The current `app_settings.currency` is a platform-level subscription setting, not a safe per-restaurant currency source.
6. Do not change `app_settings.currency`, current payment behavior, customer UI, or production schema during this discovery phase.
7. Before production rollout, test RPC composite return compatibility, JSON payloads, RLS, staff/customer flows, receipts, reports, and existing payment verification.

## Frontend currency callsite inventory

The repository contains hard-coded PKR in several separate domains. Search results include:
- Customer ordering: `CartBar.jsx`, `CartModal.jsx`, `MenuList.jsx`, `CustomerPortal.jsx`, `CustomerPaymentPanel.jsx`, and app translation strings such as `cart_place`.
- Counter/staff: `OrderCard.jsx`, `PrintableTicket.jsx`, `ShiftStats.jsx`, delivery and costing/settings components.
- Reporting: `EODReport.jsx`, `src/utils/pdf.js`.
- Platform subscription/admin: `BillingPanel.jsx`, `UpgradeGate.jsx`, `AdminPanel.jsx`.
- Some PKR occurrences are examples/defaults or platform subscription prices, not tenant order totals. They must not all be replaced mechanically.

The customer portal design remains locked. Any eventual currency wiring must preserve layout, styles, spacing, and component structure.

## Verification performed

Read-only live schema and function inspection only. No DDL, data writes, function replacements, production deployment, or customer-visible changes were made.


## Live tenant linkage check (aggregate counts only)

A read-only count query against production found:
- `restaurant_plans`: 2 rows.
- `restaurants`: 0 rows.
- Active `sessions`: 2 rows.
- `orders`: 99 rows; all 99 currently have `orders.restaurant_id IS NULL`.
- `order_payments`: 28 rows.
- Both `restaurant_plans` rows currently have no matching `restaurants` profile row.

This resolves the earlier ambiguity: for the currently deployed data model, `restaurant_plans` is the only populated tenant registry. The empty `restaurants` table must not be used as the source of tenant currency configuration for the present deployment.

The current order-to-tenant relationship is through `orders.session_id -> sessions.id -> sessions.restaurant_id`, not `orders.restaurant_id`. A safe future backfill should derive tenant identity through that relationship, then snapshot the currency only after historical currency assumptions are verified. Do not use `orders.restaurant_id` as the backfill join key in the current dataset.

The fact that all current orders have a null `restaurant_id` is pre-existing schema/data state, not introduced by this audit. Do not bulk-update it as part of currency work without a separate reviewed migration and regression plan.
