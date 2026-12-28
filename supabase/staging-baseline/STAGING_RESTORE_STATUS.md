# Get Order staging restore status

**Date:** 28 December 2026  
**Isolated staging project:** `tycwwuzagdrfuidhbrqg`  
**Production source project:** `vawynibsdxjppcaibdvo`

## Completed restore stages

| Restore migration | Status |
|---|---|
| `staging_public_schema_baseline_20261228` | Applied |
| `staging_public_acl_baseline_20261228` | Applied |
| `staging_storage_baseline_20261228` | Applied |
| `staging_realtime_publication_20261228` | Applied |
| `staging_shared_table_alignment_20261228` | Applied |

Four prior staging recovery-harness migrations were kept. The existing `staging_admin_key` table and the staging-specific `_admin_assert(text)` and `admin_reset_recovery_code(text,text)` functions were not replaced.

## Verified structural parity

| Object | Production | Staging | Result |
|---|---:|---:|---|
| Public application tables | 49 | 49 (plus 1 staging-only table) | Match |
| Application columns | 539 | 539 | Match |
| Constraints | 134 | 134 | Match |
| Indexes | 132 | 132 | Match |
| Public RLS policies | 50 | 50 | Match |
| Triggers | 15 | 15 | Match |
| Public functions | 207 | 207 (205 imported + 2 staging helpers) | Match |
| Imported function definitions | 205 | 205 | Definition hash match |
| Production function ACLs | 205 | 205 | Exact privilege-set match |
| Production table ACLs | 49 | 49 | Exact privilege-set match |
| Storage buckets | 4 | 4 | Match |
| Storage policies | 16 | 16 | Match |
| Application tables in `supabase_realtime` | 8 | 8 | Match |

The separate production publication for the Supabase-managed `realtime.messages` table was not manually recreated. The 8 app-facing tables in `supabase_realtime` are aligned.

## Data isolation

No production rows, Auth users, staff PIN hashes, recovery codes, customer/payment records, private secrets, Vault values, Storage object metadata, or uploaded files were copied.

Existing staging records remained:
- `restaurant_plans`: 2 rows
- `admin_audit_log`: 3 rows
- `staging_admin_key`: 1 row
- `storage.objects`: 0 copied rows

The four bucket metadata records and policies were recreated, but the buckets contain no production images or payment QR files.

## Remaining gate before live Auth integration tests

The production Supabase advisor reports anonymous sign-ins enabled; the staging advisor does not. The available connected Supabase tools do not provide the hosted Auth Providers configuration toggle.

Enable **Allow anonymous sign-ins** in the staging project only:
https://supabase.com/dashboard/project/tycwwuzagdrfuidhbrqg/auth/providers

Do not enable or change anything in production. Once staging anonymous sign-ins are enabled, verify a fresh anonymous sign-in and continue with synthetic branch/staff identities. No branch-aware login or rider production function changes have been made yet.

## Advisor findings

Staging shows the same 3 anonymous-callable and 134 authenticated-callable SECURITY DEFINER warnings as production. These are permission/exposure inventories, not a count of confirmed vulnerabilities. Staging has 12 RLS-enabled tables without policies: the 11 matching production tables plus `staging_admin_key`, which is intentionally locked down. The only no-primary-key finding is the staging-only helper table.

Staging's higher unused-index count is expected because its application tables are empty.

## Safety boundary

This restore was applied only to staging. No production database/schema/RLS/function/grant/Auth setting changed. The baseline SQL files are reconstruction artifacts and must never be run against production.
