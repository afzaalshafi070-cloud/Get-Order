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

## Historical Auth gate (resolved)

At the initial restore, staging anonymous sign-ins were disabled. The user enabled **Allow anonymous sign-ins** in the staging project only. A subsequent real request to the exact staging Auth endpoint succeeded and issued synthetic anonymous identities. Production Auth settings were not changed.

## Advisor findings

Staging shows the same 3 anonymous-callable and 134 authenticated-callable SECURITY DEFINER warnings as production. These are permission/exposure inventories, not a count of confirmed vulnerabilities. Staging has 12 RLS-enabled tables without policies: the 11 matching production tables plus `staging_admin_key`, which is intentionally locked down. The only no-primary-key finding is the staging-only helper table.

Staging's higher unused-index count is expected because its application tables are empty.

## Safety boundary

This restore was applied only to staging. No production database/schema/RLS/function/grant/Auth setting changed. The baseline SQL files are reconstruction artifacts and must never be run against production.


## Multi-branch staging foundation added (28 December 2026)

The following staging-only migrations have since been applied:

6. `staging_branch_ownership_foundation_20261228`
7. `staging_branch_scoped_rider_rpcs_20261228`
8. `staging_branch_scoped_rider_lifecycle_20261228`
9. `staging_explicit_branch_dispatch_context_20261228`
10. `staging_branch_aware_staff_login_20261228`
11. `staging_login_found_state_and_resume_legacy_guard_20261228`

### Database ownership and routing

- Added nullable `riders.branch_id` and `rider_area_assignments.branch_id` for legacy compatibility.
- Added composite branch+restaurant ownership constraints to sessions, branch delivery areas, riders and rider assignments.
- All five new branch ownership foreign keys are validated.
- Rider/area uniqueness now includes the branch; one rider cannot be attached to an area belonging to another branch.
- Staff rider list/create/assignment/area-update/deactivate/link/duty RPCs are branch-scoped.
- Existing unassigned legacy riders are visible as an assignment-required pool; the first branch staff transaction can attach one, and later branches cannot move it.
- Rider self-profile changes ignore `p_primary_area`; only staff can change approved routing areas.
- Rider login/resume, order listing, accept/status transitions, delivery PIN verification, completion and rating check the rider branch against the order session branch.
- The dispatch picker uses exact restaurant + branch + configured area and has no restaurant-wide/unassigned fallback.
- Checkout continues to use its existing session-owned `delivery_areas`; it was not switched to a different table.
- Automatic dispatch now takes an explicit branch when known. If an authenticated identity has active sessions in multiple branches and no explicit branch context, dispatch returns `branch_selection_required` instead of guessing based on the last active tab.

### Branch-aware counter login

- Added `staff_login_branch(..., p_branch_id)` as a separate RPC while retaining the legacy `staff_login` signature.
- The new RPC repeats the existing per-user/per-IP PIN rate-limit wrapper and calls a private branch-aware login implementation.
- For a multi-branch restaurant, branch IDs/names are returned only after a valid PIN and any required new-device Recovery Code check.
- Final login revalidates the branch belongs to the restaurant and is active.
- Active-session lookup, previous-shift lookup and new-session INSERT are branch-scoped; new sessions persist the selected `branch_id`.
- A first shift in a newly-created non-default branch is seeded only from the explicit active default branch. A brand-new multi-branch restaurant must initialize its default branch first.
- Snapshot-copy failures are no longer silently swallowed in the branch-aware login path; the transaction should fail instead of reporting an incomplete new shift as successful.
- `staff_resume` rejects inactive/mismatched branches. A legacy branchless session is mapped automatically only when exactly one active branch exists; otherwise resume fails closed.
- The Counter Dashboard now requests branch options through `staff_login_branch` and keeps the same anonymous identity, device token and tab secret for the final branch selection.
- Rider Foundation UI now uses branch-configured dropdowns and a staff-only legacy rider assignment control. Rider profile UI shows approved primary area read-only.

### Staging SQL test evidence

The following SQL tests use the actual staging schema and roll back synthetic data:
- `tests/sql/staging_branch_ownership_integration.test.sql`: concurrent branch sessions, same-branch unique session protection and cross-branch/cross-restaurant FK rejection. PASS.
- `tests/sql/staging_branch_dispatch_integration.test.sql`: actual branch picker, configured area matching, no fallback and branch-local no-area dispatch. PASS.
- The temporary Auth-claim spoofing SQL harness was removed. Do not set `request.jwt.claim.sub` or `request.jwt.claims` manually to impersonate a user.
- `supabase/staging-baseline/14_verify_multibranch_staging.sql` is the consolidated read-only verifier for object counts and static RPC contracts.

### Real Auth gate (resolved for branch login and rider identity)

Staging anonymous sign-in now succeeds against the real Supabase Auth endpoint. GitHub Actions run #197 verified PIN-checked branch discovery, two simultaneous branch sessions, tab-specific resume, rider branch isolation, rider profile area protection, ambiguous dispatch fail-closed and the per-user PIN lockout. A stricter follow-up smoke now additionally tests independent branch identities and direct Data API RLS; the complete customer QR order path is being revalidated after the private helper restoration.


### Initial Auth failure (resolved) and subsequent test runs (28 December 2026)

GitHub Actions run [#52228561705](https://github.com/afzaalshafi070-cloud/Get-Order/actions/runs/52228561705) executed the staging integration smoke job using the actual staging Supabase Auth endpoint and the staging publishable key.

The first anonymous sign-in request returned HTTP **422** with:
`anonymous_provider_disabled` / `Anonymous sign-ins are disabled`.

The script stopped at the first sign-in and did not call staff-login or rider RPCs. It created zero Auth users. The disposable SQL fixture (restaurant, plan, activation code and two branches) was removed after the run. The Auth smoke code and fixture setup SQL remain versioned so the test can be run again after the staging provider is actually enabled.

Other jobs in the same run:
- `release-check`: success
- `payment-sql-regression`: success
- `branch-foundation-contract`: success
- `rider-branch-isolation-contract`: tests completed successfully; runner teardown status was still updating when recorded.
- `staging-auth-multibranch-smoke`: failed at anonymous sign-in, before RPC tests.

**Historical interpretation:** the initial failure was fixed by enabling anonymous sign-ins in staging. Later runs confirmed real Auth sign-ins and branch/rider RPCs. The expanded customer-order test subsequently identified a missing private rate-limit schema in staging; that helper has now been restored and the full flow is being re-run.

## Final focused two-branch integration verification (28 December 2026)

GitHub Actions run #52238492035, run number 210, completed all six jobs successfully. The real staging Auth smoke verified independent staff identities for Branch A/B, tab-specific session resume, branch-scoped direct Data API reads, real customer QR order submission for dine-in and takeaway, branch-scoped rider creation/listing/login/resume/duty, protected staff-assigned delivery areas, same-user multi-branch dispatch fail-closed, PIN lockout and rejection of live session branch reassignment.

Additional staging-only hardening applied:
- 16_private_table_rate_limit_helper.sql restores the production private order/alert rate-limit helper into staging. The private schema has no tables; owner is postgres; anon and authenticated have no schema usage or function execute grant; the helper has an empty search path.
- 17_branch_switch_requires_new_login.sql rejects in-place mutation of sessions.branch_id. A branch change must use safe logout followed by branch-aware login.

The final cleanup query verified zero test restaurant, plans, activation codes, branches, sessions, staff access, orders, payments, customer access, menu items, deals, delivery areas, riders, synthetic Auth users, rate-limit counters and partial fixture records. The private rate-limit helper and branch-switch guard intentionally remain installed in staging.

The live staging Auth smoke is now an explicit workflow-dispatch input or [run-staging-auth] commit-message trigger. It is not run on ordinary pushes because its disposable fixture must first be set up and must always be cleaned after the test. See AUTH_SETUP_REQUIRED.md for the provider status and tests/integration/staging_multibranch_fixture_setup.sql / staging_multibranch_fixture_cleanup.sql for the isolated fixture.

## Additional customer-side RLS verification (28 December 2026)

The stricter live staging run [#52241016985](https://github.com/afzaalshafi070-cloud/Get-Order/actions/runs/52241016985), run number 218, completed all six CI jobs successfully. In addition to the prior run #214 coverage, two independent customer Auth identities bootstrapped their own branch QR codes, placed a dine-in order in Branch A and takeaway order in Branch B, then read menu items, deals and orders through the Data API. Each customer saw only its QR-selected branch and could not read the other branch's menu or orders.

The final staging cleanup again returned zero for fixture restaurant, plan, activation code, branches, sessions, staff access, customer orders, order payments, customer access, menu items, deals, delivery areas, riders, synthetic Auth users and rate-limit counters. The staging-only private rate-limit helper and branch-switch guard remain installed with browser-role access denied.

**Production remains untouched and rollout is still gated.** The production database currently has the legacy in-place `staff_set_current_branch` RPC and the `main` UI calls it. Focused containment PR #45 disables that UI control and supplies a server-side guard migration. Do not roll out the branch UI from this PR alone: merge/deploy the hotfix containment first, then review and release branch-aware login from this PR to restore safe branch selection.
