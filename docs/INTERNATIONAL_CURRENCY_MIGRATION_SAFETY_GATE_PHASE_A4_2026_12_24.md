# International Currency Phase A4: Migration Safety Gate

Date: 2026-12-24
Branch: international-readiness-audit
Status: read-only source/catalog review. No production changes.

## New repository findings

- The GitHub branch does not contain a conventional `supabase/migrations/*.sql` directory. It contains a collection of historical/manual SQL scripts under `supabase/`, while the live project reports 33 applied migration records through the Supabase migration ledger (verified in Phase A5).
- The live database migration ledger is therefore the authoritative record of deployed DDL. A migration must not be fabricated by assuming the repository's standalone SQL scripts are a complete ordered migration history.
- The repository's `supabase/schema.sql` is a bootstrap/production schema script with broad ALTER/UPDATE/DROP statements. It is not a safe scratch schema to apply wholesale to a production-like test database without reconstructing prerequisites and ordering.
- Existing `tests/sql/payment_core.test.sql` directly inserts fixture rows into `orders`. A new currency column must retain a safe default, and the fixture's stub prerequisites and exact runner need to be assembled before claiming regression coverage.

## Corrected live ACL state

Read-only privilege checks confirm:
- `place_customer_order`: anon=false, authenticated=true, service_role=true.
- `place_customer_order_with_location`: anon=false, authenticated=true, service_role=true.
- `customer_begin_online_payment`: anon=false, authenticated=true, service_role=true.
- `customer_place_order`: anon=false, authenticated=false, service_role=true.
- `customer_get_orders`: anon=false, authenticated=false, service_role=true.
- `customer_lookup_orders`: anon=false, authenticated=true, service_role=true.

This confirms that the legacy QR-secret-only `customer_place_order` is already retired from client roles. Keep its service_role compatibility and include it in the write-path analysis unless all trusted callers are ruled out.

## Composite-row dependency warning

The live catalog contains several functions returning `orders` or `SETOF orders`, including:
- `place_customer_order`
- `place_customer_order_with_location`
- `customer_place_order`
- `customer_lookup_orders`
- `customer_get_orders` (service_role only)
- `customer_mark_served`
- `customer_rate_order`
- `rider_update_location`
- `_payment_load_customer_order`

Adding a column to `orders` changes the composite row shape returned by these functions, even where their bodies do not insert orders. Every client that deserializes these RPC responses and all dependent SQL must be checked. This is broader than updating only the order-creation RPCs.

## Payment write-path detail

The live `customer_begin_online_payment`:
- loads the validated customer session and order,
- locks an existing payment row when present,
- updates an existing non-verified payment's method/amount/status,
- inserts a new `order_payments` row otherwise.

The future snapshot logic must copy currency from the validated order. On reuse of an existing row, it must not overwrite a previously stored currency snapshot. The existing function signature, SECURITY DEFINER flag, pinned search_path, grants, and JSON response keys must remain intact.

## Why an executable migration is not being committed yet

1. The repository has no ordered migration source matching the live 33-entry migration ledger.
2. The bootstrap schema is not a reliable disposable-database migration runner on its own.
3. The composite `orders` return shape affects multiple RPCs and frontend response consumers.
4. The full SQL fixture harness and all prerequisite files have not yet been run end-to-end against a disposable database.
5. Historical PKR backfill still requires owner confirmation.

## Safe next step

Reconstruct a clean test baseline from the exact live migration history or a sanitized schema export, run the existing SQL tests, then build a currency migration on a disposable database. Do not apply experimental DDL to production. Do not merge or deploy this branch yet.

## Production impact

None. No production DDL, data update, function replacement, grant change, RLS change, frontend change, merge, or deployment was performed.
