# Phase A5: Live Migration Ledger and Order Write-Path Verification

Date: 2026-12-24
Branch: international-readiness-audit
Scope: read-only production catalog inspection. No DDL or data changes.

## Verified live migration ledger

The live Supabase migration ledger currently contains **33 applied migrations**, from `20261221071919` through `20261224035328`. This corrects the earlier report's approximate count of 34. The exact list is returned by Supabase's migration ledger and should be used as the source of truth.

The Supabase project currently has **no development branches**. Therefore there is no existing isolated database available for migration testing.

## Order insertion paths

A fresh catalog scan found exactly **two public SQL functions whose definitions directly insert into `orders`**:

1. `place_customer_order(...)`
2. `customer_place_order(...)`

`place_customer_order_with_location(...)` delegates to `place_customer_order` and then updates the created order's location. It does not directly insert a row.

The older `customer_place_order` function is not executable by `anon` or `authenticated`, but remains executable by `service_role`. It must remain compatible until all trusted service-role callers are conclusively excluded.

## Tenant configuration schema

The live `restaurant_plans` table currently has no `currency_code`, `country_code`, `locale`, or `time_zone` columns. The current live rows are one each for `burger-blaster` and `midnight-cafe`.

This confirms the proposed tenant settings are new schema, not existing hidden configuration. Adding them with PKR / PK / en-PK / Asia-Karachi defaults is structurally plausible, but order snapshot behavior still needs to be implemented in both insertion paths and validated.

## Payment path

The current `customer_begin_online_payment` function updates an existing non-verified payment row or inserts a new row. It currently has no currency snapshot field. The intended change must:
- set currency from the already validated order snapshot;
- preserve currency when an existing payment row is reused;
- leave VERIFIED and PAYMENT_CLAIMED protections unchanged;
- preserve function signature, SECURITY DEFINER, pinned search_path, grants, and JSON response keys.

## Composite return contract

The following functions return `orders` or `SETOF orders`, so adding a column changes the composite record shape returned by PostgREST/RPC:
- `place_customer_order`
- `place_customer_order_with_location`
- `customer_place_order`
- `customer_lookup_orders`
- `customer_get_orders`
- `customer_mark_served`
- `customer_rate_order`
- `rider_update_location`

The helper `_payment_load_customer_order` also returns the `orders` composite type. Frontend consumers and SQL callers still need compatibility checks before rollout.

## Test isolation and cost gate

No development branch exists. Creating one can incur hourly compute charges. No branch has been created and no cost has been incurred. Before provisioning an isolated Supabase branch, the project/organization cost must be checked and any non-zero recurring charge explicitly approved by the owner.

Until an isolated database is available, it would be misleading to claim the migration or payment regression suite has passed. The existing currency unit tests remain the only completed automated tests for this workstream; they do not test the live database migration.

## Production impact

None. No production DDL, data writes, RPC replacements, grants, RLS changes, merge, or deployment occurred.
