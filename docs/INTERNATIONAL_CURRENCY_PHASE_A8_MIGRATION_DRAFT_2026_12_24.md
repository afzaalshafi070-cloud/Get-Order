# Phase A8: Tenant Currency Snapshot Migration Draft

Date: 2026-12-24
Status: Draft only. Not applied to Supabase. Not an executable Supabase migration.

## Files

- `docs/drafts/20261224090000_tenant_currency_snapshots.sql.txt` (plain-text draft only; deliberately outside Supabase migration discovery path)

## Design

The migration is additive and uses database triggers rather than replacing the live order-creation RPC bodies.

1. `restaurant_plans` stores tenant defaults: `currency_code`, `country_code`, `locale`, `time_zone`.
2. `orders.currency_code` is captured from the validated session's restaurant plan before insert.
3. `order_payments.currency_code` is copied from its linked order before insert.
4. Updates cannot rewrite an existing order/payment currency snapshot.
5. Existing order/payment rows receive PKR from the new column defaults. The 8 orphan orders remain without tenant ownership; they are not linked to a restaurant.
6. Subscription billing currency remains separate and unchanged.

## Compatibility

- Existing order RPC signatures remain unchanged.
- Existing RPCs returning the `orders` composite type naturally include the additive column in their returned row shape. This still requires client-consumer compatibility checks before production rollout.
- Existing inserts that omit currency continue to work via the PKR default.
- Payment retries that update an existing payment row preserve its original currency.
- Trigger functions use a pinned search_path and do not add client-executable RPC grants.
- No RLS policy or table grant is changed.

## Important validation caveats

The database format constraints validate currency/country code shape, not membership in the complete ISO registries. The application currency utility validates currency support through `Intl.NumberFormat`. A future tenant-settings UI/API must validate IANA time-zone and BCP 47 locale identifiers before accepting them.

## Required before production

- Owner approval that all existing historical orders/payments should remain PKR.
- Confirm that all order insertions have a valid `session_id` (orders FK already enforces this).
- Run this migration on a disposable local PostgreSQL database restored from schema and fixtures. No paid Supabase branch is to be created.
- Run all existing SQL payment/order regression tests.
- Verify trigger behavior against existing BEFORE INSERT triggers and order/payment fixture setup.
- Verify every client that consumes `orders` composite RPC responses tolerates the new `currency_code` property.
- Verify order/payment currency immutability and tenant isolation with at least two test tenants (PKR and a non-PKR currency).
- Only then consider a separately approved production migration and subsequent frontend formatting work.

## Migration discovery safety

The SQL draft is intentionally stored under `docs/drafts/` with a `.sql.txt` suffix. It is not inside `supabase/migrations/`, so Supabase CLI migration discovery will not treat this untested draft as a deployable migration. Do not move it into the migrations directory until the repository migration history and a disposable PostgreSQL test baseline have been reconstructed and verified.

## Safety status

No production DDL, data writes, function replacement, grant/RLS change, merge, or deployment was performed. Customer Portal UI/design remains untouched.
