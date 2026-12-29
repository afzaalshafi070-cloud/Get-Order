# Get Order database baseline reconstruction inventory
Date: 2026-12-24
Branch: international-readiness-audit
Scope: read-only inspection only

## Repository findings
- supabase/migrations/ is absent on both main and international-readiness-audit.
- supabase/schema.sql exists, but it contains only 10 explicit CREATE TABLE declarations.
- The repository contains standalone SQL patch files, not a complete ordered migration chain.
- The current live migration ledger has 32 rows. The earlier audit's 33-row statement was a counting error and has been corrected.

## Live public schema inventory
| Object | Count |
|---|---:|
| Tables | 49 |
| Tables with RLS enabled | 49 |
| RLS policies | 50 |
| Public functions | 202 |
| User-defined triggers | 15 |
| Views/materialized views | 0 |
| Public enum types | 0 |

Observed extensions: pg_stat_statements, pg_trgm, pgcrypto, plpgsql, supabase_vault, uuid-ossp.

## Why the existing schema.sql is not a baseline
The 10 explicit table declarations do not cover the 49 live tables. A baseline also needs the exact constraints, indexes, policies, functions, trigger definitions, grants, ownership, extensions, and dependencies. The standalone patches do not prove exact correspondence to every migration row in the live ledger.

## Safe next step
Obtain a schema-only dump from the existing Supabase project using a read-only CLI/SQL environment, such as Supabase CLI db dump --schema-only or pg_dump --schema-only. Retrieve the exact SQL bodies for the 32 applied migration rows where available. Compare these artifacts before constructing any migration directory or applying the currency draft.

The export must exclude row data, secrets, auth user data, and storage objects. Do not create a Supabase development branch solely for this task because it may incur hourly compute charges.

## Explicit safety boundary
No production schema, data, functions, grants, policies, or deployment were changed during this inventory. Do not promote the currency migration until a complete disposable-schema replay passes.

## Currency draft compatibility check (read-only live catalog)
The current live database has nine user-defined triggers on `public.orders`, two on `public.sessions`, and no user-defined triggers on `public.order_payments`. Existing order triggers include delivery verification, rate limiting, stock handling, loyalty crediting, protected-field checks, and updated-at handling.

The existing `protect_order_system_fields()` function has a staff-authorized path for protected order-field updates. The first currency draft also rejected every `session_id` change, which would have narrowed that existing behavior unnecessarily. The draft was corrected on this feature branch: order currency remains immutable, but the currency trigger no longer blocks or rewrites the existing session reassignment behavior. A regression fixture now checks that changing a session does not change the order's original currency snapshot. Payment-to-order reassignment remains blocked to preserve the payment audit relationship.

This compatibility adjustment is draft-only. It has not been applied to production and still requires full baseline replay testing before approval.
