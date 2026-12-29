# Get Order staging schema baseline

A schema-only snapshot of production project `vawynibsdxjppcaibdvo`, generated on 28 December 2026 by read-only catalog inspection.

## Included
- 49 public tables and their columns/defaults/identity fields
- 134 primary, unique, foreign-key, and check constraints
- 67 non-constraint indexes
- 205 production public function definitions (plus isolated private rate-limit helper restored separately)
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

## Current restore status

The core public schema, ACLs, Storage bucket metadata/policies, Realtime application publication membership, and pre-existing `restaurant_plans` nullability/default alignment have been applied to isolated staging. See `STAGING_RESTORE_STATUS.md` for object-count verification and the one remaining Auth dashboard setting required before real anonymous-auth integration tests.

**Do not run these staging SQL files against production.** They contain database DDL/ACL policy definitions intended only for the staging project.

## Private helper restoration (28 December 2026)

The production application also uses one non-exposed `private` schema helper:
`private.enforce_table_rate_limit(uuid,text,text,integer,integer)`.
It is used by order/alert insert triggers and is not granted to `anon` or `authenticated`.
The matching function definition and private schema ownership/ACL restriction are captured in
`16_private_table_rate_limit_helper.sql` and applied to isolated staging only.


## Branch-aware Storage policy patch

After the branch ownership and rider lifecycle migrations, apply `18_rider_photo_storage_policy_security_definer.sql` in staging. The corresponding reviewed production migration is `../migrations/20261228150000_fix_rider_photo_storage_rls.sql`; do not run it in production before approval and successful staging integration tests.
