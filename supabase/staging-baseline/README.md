# Get Order staging schema baseline

A schema-only snapshot of production project `vawynibsdxjppcaibdvo`, generated on 28 December 2026 by read-only catalog inspection.

## Included
- 49 public tables and their columns/defaults/identity fields
- 134 primary, unique, foreign-key, and check constraints
- 67 non-constraint indexes
- 205 production public function definitions
- 50 public RLS policies
- 15 triggers

## Staging preservation
- Destination: existing isolated staging project `tycwwuzagdrfuidhbrqg`.
- No production rows, users, password/PIN hashes, recovery codes, payment data, customer data, private secrets, storage objects or files are included.
- The staging-only `staging_admin_key`, `_admin_assert(text)`, and `admin_reset_recovery_code(text,text)` helpers are intentionally preserved.
- Existing stage tables are not dropped. Missing columns in `restaurant_plans` are added with `ADD COLUMN IF NOT EXISTS`.
- Production schema object definitions only. Auth/Storage managed schemas, bucket metadata, Storage policies, Auth provider configuration, Vault secrets, Realtime publication membership, table/function grants and default privileges are separate restore steps.
- Never run the generated SQL against production.

## Safety
This is an initial catalog-generated core snapshot. Run it only in staging after reviewing the remaining ACL/Storage/Realtime restoration files and verify object counts after application.
