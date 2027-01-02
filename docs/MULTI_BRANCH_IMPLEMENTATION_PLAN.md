# Multi-branch implementation: safe execution plan

Status: staging implementation and automated integration validation complete; production rollout remains gated. No production schema, data, Auth configuration or Cloudflare production deployment has been changed.

## Confirmed application path
- The Counter Dashboard currently calls `staff_login` with restaurant name, PIN, activation code, tab secret, silent flag and device token. It sends no branch identifier.
- The live `_staff_login_unratelimited` chooses active sessions by restaurant only and clones the most recent restaurant session. It must become branch-aware before independent counters are possible.
- Branch listing and switching currently happen inside Settings after login. A post-login branch switch is too late to select the correct active session.
- The live unique partial index already allows one active session per restaurant/branch pair. Preserve this invariant.
- The customer portal and order path are session-bound. Keep QR secrets, orders and payment state session-specific.

## Three implementation batches

### Batch 1: branch-aware staff login and resume
- Add a server-validated branch selection step before PIN login for restaurants with multiple active branches.
- Keep single-branch login backward-compatible: resolve its only active/default branch automatically.
- Add a server-validated branch selection to interactive login; scope active-session lookup, stale-session reclaim, previous-shift lookup and every shift-copy query to that branch.
- Keep `staff_resume(p_tab_secret)` unchanged: it already resolves the exact authenticated user + tab-secret session. Validate that its linked session and branch are still active server-side; do not accept a client-supplied branch ID for resume.
- Preserve PIN rate limits, new-device recovery checks, activation behavior, tab-secret identity, heartbeat lease and one-active-session-per-branch constraint.
- Do not allow a client-supplied branch UUID to select a branch belonging to another restaurant.

### Batch 2: branch-owned configuration
- Introduce canonical branch-owned menu, deals, delivery areas and promo settings.
- Use explicit, validated branch_id + restaurant_id ownership constraints.
- Migrate existing session configuration only after row-level comparison and deterministic source selection. Keep original session rows as rollback snapshots during transition.
- New shifts must load only their branch's canonical configuration. Never fall back to the restaurant's globally latest session.
- Keep customer checkout reading the selected branch's area charges and keep QR/session lookup bound to the correct branch session.

### Batch 3: branch-scoped operations and rider routing
- Scope counter/kitchen order feeds, payment review queues, rider lists and dispatch to the intended branch where the product requires branch isolation.
- Store rider branch assignment and validate the selected branch/area against the authenticated staff session.
- Dispatch only to an active rider assigned to the exact order branch and delivery area. Remove restaurant-wide no-assignment fallback.
- Keep rider profile RPC signature compatible, but ignore caller-supplied primary area; only staff can assign areas.

## Acceptance tests before production migration
- Two branches can have active staff sessions simultaneously.
- Branch A login/resume never resumes or reclaims Branch B's session.
- New shifts copy only their own branch's settings.
- Cross-restaurant branch IDs are rejected by the database.
- Menu, deal and delivery-area names/prices/charges remain branch-isolated.
- QR order, customer checkout, payment claim/review, kitchen, rider accept and PIN completion remain functional.
- Existing single-branch restaurants retain the current login experience.
- No customer portal visual changes.

## Test status and limitations
- `tests/sql/branch_foundation_contract.test.sql` is a PostgreSQL 16 contract fixture. It checks required relational invariants, not the live Supabase RPC implementation.
- The existing payment SQL regression suite remains separate and unchanged.
- A real two-branch runtime/RLS/Realtime/Storage test still requires an isolated Supabase project. Do not create a paid Supabase branch without approval.
- Do not apply production DDL or deploy frontend changes until the real migration and RPC tests pass.


## Latest verification (27 December 2026)
- GitHub Actions PR run 52069791013 completed successfully.
- `release-check`: PASS.
- `payment-sql-regression`: PASS.
- `branch-foundation-contract`: PASS (PostgreSQL 16 isolated fixture).
- Production database was inspected read-only. The live login RPC signature currently has no branch parameter; `staff_resume` also accepts only a tab secret. The frontend LoginGate currently asks for restaurant name + PIN + optional recovery/activation code and submits no branch selection.
- The live login function's new-shift path clones menu/deals/delivery areas from the latest restaurant session, and it does not copy/link `branch_id` into the new session. This is a confirmed cross-branch cloning defect.
- A safe implementation cannot be validated by the current contract fixture alone: actual auth.uid(), rate-limit wrapper, device recovery, tab-secret lease, branch constraints, session clone, RLS and QR flows need an isolated Supabase integration environment. No free isolated Supabase branch is available in the current project context; do not create a paid branch or alter production as a substitute.
- Therefore the three CI checks are green, but branch-aware login/configuration is NOT implemented yet and PR must remain draft/unmerged until the real integration test is added and passed.


## Authentication contract review (27 December 2026)

A deeper read-only review of the live RPC definitions and current frontend changed one part of the initial design:

- The current `staff_resume(p_tab_secret)` already resolves the exact `staff_access` row by authenticated user + tab secret, then resumes that row's exact active session. The session itself carries `branch_id`. Therefore, adding a client-supplied branch ID to silent resume is unnecessary and would create another input that could disagree with the server-owned session. Keep the resume signature unchanged; validate that the linked session is still active and its branch is active.
- The actual blocker is interactive login and new-shift creation. `_staff_login_unratelimited` currently searches active sessions by restaurant only, and its previous-shift query also searches by restaurant only. Its clone copies menu, deals, delivery areas, theme and costing/inventory from that restaurant-wide latest session. These lookups must all use a server-validated selected branch.
- The current public wrapper `staff_login` applies per-user and per-IP restaurant PIN rate limits, then calls `_staff_login_unratelimited`. Any new branch-aware path must preserve those exact buckets and failure accounting. Do not add a second PIN-check endpoint that bypasses or resets these limits.
- Current frontend login creates a fresh anonymous identity, obtains a tab secret, and calls `staff_login`. Silent resume separately reuses the existing anonymous identity and tab secret. Preserve this identity lifecycle and do not clear the active tab identity during a branch-selection preflight.

### Safe pre-login branch selection design

Do not expose a public branch-list endpoint keyed only by restaurant name. That would allow branch enumeration.

Preferred two-stage contract, subject to real integration tests:
1. Staff enters restaurant name and PIN in the existing login form.
2. A rate-limited server RPC validates restaurant, PIN, plan access, and new-device recovery requirements, then returns only active branch IDs and display names for that restaurant. It must not create a session, change device binding, consume activation codes, or reveal contact/address/phone fields.
3. For a single active branch, the frontend can proceed automatically without an extra choice screen. For multiple branches, show a simple branch choice using the returned short list.
4. Final login RPC validates the branch ID belongs to the resolved restaurant and is active, rechecks PIN/recovery state, and performs the existing active-session/resume/takeover/new-shift logic scoped to that branch.
5. The final login path retains the current per-user and per-IP PIN failure limits. Preflight attempts must also be rate-limited and must not become a cheaper PIN oracle. Avoid counting one wrong PIN twice across the two phases; define one shared attempt-accounting contract and test it.

Open design issue before coding: the two-stage preflight must not let a user enumerate valid PINs or infer branch existence through distinguishable response timing/errors. The implementation should return a generic invalid-credentials response and only return branch options after successful PIN and recovery validation. Recheck credentials in the final transaction to close the time-of-check/time-of-use gap.

### Live schema constraints verified

- `sessions_one_active_branch_idx` enforces one active session per restaurant + branch (including the legacy NULL-branch sentinel). Preserve it.
- `staff_access_session_id_key` enforces one staff-access row per session. The user index is non-unique, so a single authenticated user can hold different tab-secret access rows for multiple branch sessions.
- `sessions.branch_id` currently has a simple FK to `restaurant_branches(id)`; it does not itself prove that the branch belongs to the same restaurant. Add/validate a composite ownership constraint only through a tested migration, after confirming existing data and all dependent references.
- `restaurant_branches` currently has one-active-default unique index per restaurant and a unique restaurant/name pair. Keep the single active default invariant.

Production branch inventory currently reports Burger Blaster: 2 active branches, 1 active default; Midnight Cafe: 1 active branch, 1 active default. This is read-only inventory at review time.

No application code, production schema, or Cloudflare deployment was changed by this review.


## Branch-scoped shift selection contract test added (27 December 2026)

The PostgreSQL 16 fixture now also covers the session-snapshot behavior that the live login RPC currently gets wrong:

- The selected prior shift must be looked up using both restaurant ID and selected branch ID.
- Menu snapshot rows copied into a new shift must come only from that branch's prior session.
- A Branch B menu row must not be copied into a Branch A shift.

This is still a relational contract fixture, not execution of the production `_staff_login_unratelimited` function. The live function still needs a fully isolated integration harness before any SQL migration or frontend login change can be safely proposed. No production data or deployed code was changed.


## Live login RPC source review (27 December 2026)

The complete current production definitions of `staff_login`, `_staff_login_unratelimited`, and `staff_resume` were read with a read-only catalog query. This confirms the exact implementation requirements below; no production function was executed or changed.

### Interactive login defects to correct together

1. The active-session lookup filters only by `restaurant_id` and `is_active`, then chooses the latest session. It must additionally match the server-validated selected branch, including an explicit and safe legacy-NULL branch rule.
2. The previous-shift lookup filters only by `restaurant_id`. It must match the selected branch and select only the latest prior shift for that branch.
3. The new-session INSERT does not include `branch_id`. It must persist the validated branch ID before the active-session unique index is relied upon.
4. The menu, delivery-area, deal, raw-material, overhead and recipe snapshot copies are all sourced from `v_old.id`. This is safe only after `v_old` has been selected from the same validated branch. Recipe remapping must continue to join old/new menu and ingredient rows within the new and old sessions respectively.
5. Delivery-area, deal, and costing/inventory copy sections currently use nested `EXCEPTION WHEN OTHERS THEN NULL` blocks. These can silently create an incomplete new branch shift while returning success. Replace silent swallowing with explicit, logged/returned failure semantics so the whole new-shift transaction rolls back rather than presenting partial setup as success. Do not change this until each copy path is covered by fixture tests.
6. Device recovery and plan-access validation happen before the active-session and new-shift paths. Preserve their ordering and ensure branch preflight cannot update device binding or consume activation state.
7. First-ever activation currently creates a branchless session and consumes the activation code. The migration must define a deterministic default-branch assignment for this path, or preserve a deliberate legacy-NULL compatibility mode. It must not accidentally create a session outside the branch uniqueness model.

### Resume contract

The current `staff_resume(p_tab_secret)` looks up the exact `staff_access` row by authenticated UID and tab secret, then loads that exact active session. Keep this RPC signature and identity lifecycle. Add a server-side check that a non-NULL linked branch belongs to the same restaurant and remains active; invalid/inactive branch sessions should fail closed and must not be silently rebound to another branch. Preserve heartbeat updates only after successful validation.

### Rate-limit contract

The public `staff_login` wrapper currently enforces the 5-per-user and 30-per-IP failure buckets over 15 minutes, records only `INVALID_PIN`, clears only the successful user's bucket, and leaves the shared IP bucket intact. Any branch preflight/final-login design must not create an unmetered PIN oracle, double-count one failed attempt, or reset the shared IP protection. Keep generic credential errors for unknown restaurant, wrong PIN, and invalid branch until credentials have been validated.

### Additional required integration cases

- Branch A and Branch B can each have an active session simultaneously; a second active session for the same branch is rejected by the existing unique index.
- A Branch A login cannot resume, reclaim, or copy Branch B's session, even if Branch B is the restaurant's most recently created shift.
- New shift creation writes the validated `branch_id` and copies menu, delivery areas, deals, costing, inventory, and recipes only from that branch's latest prior session.
- Any failure in one required snapshot-copy step rolls back the entire new-shift transaction; no partially configured session is returned as success.
- First activation for a restaurant with no branch, a single active branch, and multiple active branches follows an explicitly tested branch-resolution rule.
- A branch deactivated between preflight and final login is rejected by final transactional revalidation.
- Resume rejects an inactive/mismatched branch without changing tab identity or falling back to a different session.
- Wrong PIN attempts through both preflight and final login remain subject to the same per-user and per-IP rate-limit budgets.

This source review narrows the blocker but does not remove it: a real isolated Supabase integration target is still required to exercise `auth.uid()`, rate-limit helpers, device recovery, activation codes, session locking, snapshot copies, and resume behavior. No paid test branch was created, no production SQL was changed, and no deployment was made.


## Session default-branch trigger and first-activation audit (27 December 2026)

A read-only production catalog inspection found a BEFORE INSERT trigger on `public.sessions`:

- Trigger: `sessions_default_branch_trigger`
- Function: `set_session_default_branch()`
- Current behavior when `NEW.branch_id IS NULL`: it first selects the most recently created session's `branch_id` for that restaurant; only if that result is NULL does it select the active default branch.

This is unsafe as the branch-selection mechanism for multi-branch login. It can silently assign a new session to whichever branch happened to have the newest session, rather than the branch explicitly selected by staff. It also means the login function's omission of `branch_id` is not harmless when a restaurant already has sessions. The login implementation must explicitly set the validated branch ID; the trigger must never be treated as a substitute for branch authorization.

The first-activation path needs a deliberate rule too:

- The current `self_register_restaurant` creates a restaurant plan and activation code, but does not create a branch.
- The current admin restaurant creation path also creates a plan/activation record without a branch in the newer overload.
- The first staff login creates a session without a branch ID. If no branch exists yet, the current trigger cannot resolve one and the session remains branchless.

Required design before migration:

1. Ensure new restaurant provisioning creates exactly one active default `Main Branch` in the same transaction as the plan/activation setup, or provide a tested equivalent first-activation branch-creation flow.
2. For existing restaurants with exactly one active branch, auto-resolve that branch server-side. For multiple active branches, require a PIN-validated selection.
3. For legacy branchless sessions, allow only a deliberate one-time mapping when exactly one active branch exists; reject ambiguous multi-branch cases rather than guessing.
4. Make the session INSERT explicitly persist the selected branch. Rework the trigger so it does not choose a branch based on the latest session. Preserve explicit non-NULL branch IDs unchanged and fail closed when branch resolution is ambiguous.
5. Add tests for restaurant with no branches, one branch, multiple branches, inactive default branch, and concurrent branch provisioning/login. Ensure first activation code and initial PIN are consumed only once and only after all branch validation succeeds.

Read-only production inventory query on 27 December 2026 found no restaurant plan with zero active branches and no session with a NULL branch ID. This is a current-state observation, not a guarantee for newly registered restaurants; the registration functions above still do not provision a branch.

No production trigger, function, registration flow, data, or frontend was changed. No test was run against production.


## Default-branch provisioning contract added (27 December 2026)

The PostgreSQL 16 branch fixture now also asserts:
- A restaurant's existing active default branch identity remains stable when provisioning is repeated.
- An inactive historical default may remain without blocking the active default.
- A second active default for the same restaurant is rejected by the database uniqueness constraint.

Latest fixture commit: `bbfa0439b22bdffbd3ec853e72059d5a02297904`.

This is still an isolated contract test, not a production provisioning implementation. The latest prior CI run `52089750454` passed all three jobs before this additional test was committed. CI for the new commit has not yet been observed. Cloudflare is building a branch preview only; production remains untouched.


## Provisioning contract CI verification (27 December 2026)

- The default-branch provisioning fixture now executes an idempotent test model twice and verifies that the same branch ID is retained.
- It also verifies that an existing active branch without a default is promoted rather than duplicated, inactive historical defaults are harmless, and a second active default is rejected.
- An initial CI attempt exposed a missing `created_at` field in the isolated fixture. The fixture schema was corrected, and the rerun completed successfully.
- Latest verified commit: `641ee8095c35d1732988f8b3e050a95cbe72ad03`.
- GitHub Actions run `52149761349`: `release-check`, `branch-foundation-contract`, and `payment-sql-regression` all PASS.
- This remains a contract model only. It does not alter or prove the live restaurant provisioning RPCs. No production database, customer UI, or Cloudflare production deployment was changed.

## Frontend integration map confirmed from repository source (27 December 2026)

Read-only source inspection confirmed the actual component locations and call boundaries:

- `src/components/LoginGate.jsx` owns the current login form and calls `onSubmit(name, pin, activationCode)`. It is the correct place to add a branch-choice state only after the backend has validated credentials and returned branch options. Keep registration and recovery screens intact.
- `src/pages/CounterDashboard.jsx` owns `login(name, pin, activationCode)`, creates the fresh anonymous identity, checks the authenticated session, obtains the tab secret, and calls `supabase.rpc('staff_login', ...)`. The eventual selected branch must be passed through this existing path without changing the identity lifecycle.
- `CounterDashboard.jsx` also owns silent resume through `staff_resume({p_tab_secret})`. Do not add branch selection to this resume call; keep session ownership server-side.
- The dashboard renders `<LoginGate onSubmit={login} ... />`; branch selection can be threaded through a narrowly scoped callback contract without touching customer portal components or their styling.
- `LoginGate.jsx` also owns self-registration. The current registration RPC returns activation/recovery codes. Provisioning the first active default branch belongs in the server-side registration transaction, not in client-side code after registration succeeds, otherwise an activation code could be issued for a restaurant with no usable branch.

### Guardrails for the first implementation patch

1. Keep the login form's existing visual layout for single-branch restaurants. A branch choice is shown only after the server has authenticated the PIN/recovery state and only when multiple active branches exist.
2. Never query `restaurant_branches` directly from the unauthenticated client by restaurant name.
3. Do not call `ensureAnonymousAuth`, create a tab secret, consume activation codes, or bind a device during branch discovery. The current login path does those things only for the final login attempt.
4. Final login must revalidate credentials and branch ownership inside the same transaction that selects/reclaims/creates the branch session.
5. Preserve `staff_resume`, its tab-secret behavior, heartbeat lease, recovery checks, and PIN rate-limit wrapper.
6. Do not edit customer portal components, shared styles, restaurant theme, QR routes, or existing customer workflows as part of the branch selector.

No frontend or SQL implementation was changed in this source-mapping pass.

## Verification update (27 December 2026, latest branch head a349fbc)
- GitHub Actions run 52152170227 completed successfully on the latest branch head.
- All three jobs passed: `branch-foundation-contract`, `payment-sql-regression`, and `release-check`.
- Cloudflare Pages created a successful branch preview for this commit at `https://work-branch-scoped-rider-sec.get-order.pages.dev`. This is a preview only; production was not changed.
- The latest fixture now covers branch-specific delivery-area charges, theme, costing, inventory, and recipe snapshots in addition to menu/deal/session/default-branch/login-resolution contracts.
- These tests still model the required invariants in an isolated PostgreSQL fixture. They do not execute the live Supabase login RPC or prove live RLS/Realtime/Storage isolation.
- PR #42 remains draft and unmerged. No production migration or customer-facing design change was made.

## Execution status update (28 December 2026)

**Staging verification: PASS for the focused two-branch staff, customer QR, RLS and rider workflows. Production rollout: NOT APPROVED / NOT DEPLOYED.**

Implemented on the isolated staging project and working branch:

- PIN-verified pre-login branch discovery and branch-aware counter login. Single-branch compatibility remains through the existing staff_login wrapper.
- Separate sessions/QR secrets and staff access rows per branch. Tab resume remains bound to authenticated user + tab secret + exact session.
- Branch-specific session configuration snapshots: menu, deals, delivery areas, theme and costing/inventory copy from the selected branch's prior shift. This is a session-snapshot model, not a new canonical branch_menu_items table.
- Branch-scoped rider ownership, area assignments, rider portal identity, rider operations and delivery dispatch.
- PIN throttling transaction fix: failed attempts are persisted; the sixth attempt is blocked after five failures.
- Server-side guard prevents changing a live session's branch_id. Settings now performs a safe logout and requires a fresh branch-aware login. It blocks the switch while open/unpaid orders or unresolved service requests remain.
- Admin-only one-time new-device Recovery Code rotation, with hash-only storage, no code in audit log, and isolated PostgreSQL regression coverage.
- Staging-only restore of the private order/alert rate-limit helper with the same owner/search path/ACL restrictions as production.

### Live test evidence

GitHub Actions run #52238492035, run number 210, completed all six jobs successfully:

1. release-check
2. payment-sql-regression
3. branch-foundation-contract
4. rider-branch-isolation-contract
5. admin-recovery-code-regression
6. staging-auth-multibranch-smoke

The live staging smoke used actual Supabase anonymous Auth identities for two independent staff branches, two customer identities and one rider identity. It covered branch discovery, independent sessions and tab resumes, direct Data API RLS isolation for menu/deals/delivery areas/orders, Branch A dine-in and Branch B takeaway QR order submission, rider visibility/assignment isolation, rider login/resume/duty, staff-approved area protection, same-user multi-branch dispatch fail-closed, PIN lockout and rejection of in-place branch reassignment.

After the run, the disposable test restaurant, branches, sessions, orders, customer access, menu/deals, delivery areas, riders, synthetic Auth users and PIN rate counters were deleted. The final staging verification returned zero for every fixture count. Only the staging private helper and branch-switch guard remain installed.

### Explicit remaining boundaries

- Branch-count limits, tier inclusions and additional-branch pricing are not implemented because their commercial values and limits have not been approved. Do not invent prices or block branch creation using assumptions.
- Live Realtime event delivery between physical devices/tabs, Storage image upload/download ACLs, thermal printing and a full buyer-device acceptance pass are not certified by this staging smoke.
- Third-party penetration testing, formal load testing and disaster-recovery restore drill remain separate buyer-readiness tasks.
- Branch UI currently uses per-branch session snapshots. A future normalized canonical branch-configuration model would be a separate migration and must not be mixed into this rollout.
- No production Supabase schema/data/Auth setting and no Cloudflare production deployment was changed. PR #42 remains draft/unmerged pending final code review and explicit release approval.

### Safe live staging test procedure

The real Auth smoke is no longer run on every ordinary push because its disposable staging fixture is deliberately created outside CI. First apply tests/integration/staging_multibranch_fixture_cleanup.sql, then tests/integration/staging_multibranch_fixture_setup.sql to the isolated staging project. Run the GitHub Actions workflow manually with run_staging_auth_smoke=true, or push a commit whose message includes [run-staging-auth]. Always run the cleanup SQL after the test and verify all fixture counts are zero. Never use the production project for this fixture.

## Additional customer-side RLS verification (28 December 2026)

The stricter live staging run [#52241016985](https://github.com/afzaalshafi070-cloud/Get-Order/actions/runs/52241016985), run number 218, completed all six CI jobs successfully. In addition to the prior run #214 coverage, two independent customer Auth identities bootstrapped their own branch QR codes, placed a dine-in order in Branch A and takeaway order in Branch B, then read menu items, deals and orders through the Data API. Each customer saw only its QR-selected branch and could not read the other branch's menu or orders.

The final staging cleanup again returned zero for fixture restaurant, plan, activation code, branches, sessions, staff access, customer orders, order payments, customer access, menu items, deals, delivery areas, riders, synthetic Auth users and rate-limit counters. The staging-only private rate-limit helper and branch-switch guard remain installed with browser-role access denied.

**Production remains untouched and rollout is still gated.** The production database currently has the legacy in-place `staff_set_current_branch` RPC and the `main` UI calls it. Focused containment PR #45 disables that UI control and supplies a server-side guard migration. Do not roll out the branch UI from this PR alone: merge/deploy the hotfix containment first, then review and release branch-aware login from this PR to restore safe branch selection.


## Current verified state (28 December 2026)

The branch-aware implementation is installed and verified in the isolated Get Order Staging project. Earlier planning notes above are retained as implementation history, not as the current feature status.

Verified in GitHub Actions run #218:
- Branch pre-login discovery after valid PIN, separate active sessions and branch/tab-specific resume.
- Cross-branch staff identity and logout isolation.
- Direct Data API RLS isolation for menu items, deals, delivery areas and orders.
- Real customer QR bootstrap plus dine-in and takeaway order placement into the selected session.
- Customer reads restricted to the QR-selected branch.
- Rider visibility, creation, assignment, portal login/resume/duty and staff-approved primary area.
- Dispatch fails closed when one Auth identity owns multiple active branch sessions.
- Persistent five-attempt PIN lockout.
- Admin Recovery Code rotation regression.
- Payment/delivery and branch-ownership contract tests.

Verified separately in hotfix PR #45 / run #217:
- A live session cannot change its branch ID in place. Same-branch selection is idempotent; cross-branch selection is rejected without moving the original QR/session.

Cloudflare Preview currently inherits production Supabase environment variables. Do not place live orders or change business data from a branch Preview. Live integration tests must target the isolated staging Supabase endpoint directly.

Verified in expanded live staging CI run #238:
- Real Supabase Realtime WebSocket order events are delivered only to the staff session bound to the matching branch.
- Restaurant-logo Storage upload, public read, owner delete and cross-branch staff denial.
- Rider-photo Storage upload, public read, owner delete and non-rider staff denial.
- Rider can update their own image after rider portal login; staff cannot write into rider-private folders.
- Rider-photo Storage ownership fix passes with the rider portal session table remaining RLS deny-all.
- Six CI jobs passed, including release build, payment/delivery, branch ownership, rider isolation, admin Recovery Code and live staging Auth/Storage/Realtime smoke.

Still not certified:
- Real thermal printer hardware.
- Full buyer-owned device acceptance.
- Formal concurrent load testing, independent penetration testing and a disaster-recovery restore drill.

These remaining items must be closed or explicitly accepted as release limitations before describing the product as fully production-certified. Do not change the locked customer portal design to address them.


## Live integration-test execution (28 December 2026)

The expanded staging smoke test now includes real Realtime WebSocket delivery checks and Storage HTTP upload/download/delete ACL checks for session logos and rider photos. It uses only disposable staging sessions and Auth identities. The CI workflow's live job is deliberately opt-in: apply the fixture setup SQL on staging first, then push a commit whose message contains `[run-staging-auth]` (or dispatch the workflow with its staging smoke input). The script attempts Storage cleanup in its `finally` block; also run the fixture cleanup SQL and verify counts after each test attempt.


### Restaurant-name login compatibility

The real counter login accepts the restaurant name typed by staff. The branch-login plan lookup fallback now orders by `restaurant_plans.updated_at` and `activated_at`; it must not reference a `created_at` column that does not exist in the production/staging `restaurant_plans` table. The live smoke test now submits the actual display name for staff login while continuing to use the restaurant ID for customer QR, order, rider dispatch and other ID-scoped APIs.


## Rider photo Storage policy finding and fix (28 December 2026)

The live staging Storage test confirmed the existing `rider-photos` upload policy queried `rider_portal_sessions` directly. That table deliberately has an RLS deny-all policy, so the authenticated rider could not upload a profile photo even after successful rider login.

A narrowly scoped `SECURITY DEFINER` predicate, `public.rider_portal_can_manage_photo(text)`, now checks the authenticated user ID, rider folder ID, active portal-session state and last-seen window. The rider-photo INSERT/UPDATE/DELETE policies call only this helper. Public-read behaviour and every other bucket policy remain unchanged.

The same defective direct-table policy was confirmed in production by read-only audit. The migration `supabase/migrations/20261228150000_fix_rider_photo_storage_rls.sql` is ready in this PR, but has **not** been applied to production. It must be reviewed and explicitly approved before production execution. The live rider-photo upload, cross-user denial, owner delete and metadata-removal tests must all pass in staging first.


## Final expanded staging verification (28 December 2026, GitHub Actions run #238)

The live staging smoke test passed after the rider-photo Storage RLS correction. It exercised real Auth, REST, Storage and WebSocket APIs:
- Separate branch staff identities and tab secrets; branch-specific login/resume and logout isolation.
- Real QR bootstrap, branch-scoped customer order placement and customer Data API isolation.
- Realtime event fan-out restricted to the matching branch session for both branches.
- Restaurant logo upload/read/delete and cross-branch write/delete denial.
- Rider photo upload/read/delete by the authenticated rider, with staff upload/delete denied.
- Rider profile cannot override its approved area; rider login/resume/duty/orders are branch-scoped.
- Ambiguous multi-branch dispatch fails closed; five-attempt PIN limit persists and locks the caller.
- Full fixture cleanup verified zero test restaurant, plan, branches, sessions, orders, riders, staff access, anonymous Auth users, Storage objects and rate-limit counters.

The live Storage test exposed a rider-photo policy bug that also existed in production. Staging is fixed with `rider_portal_can_manage_photo(text)`, a narrowly scoped SECURITY DEFINER predicate. Production remains unchanged; the production migration is ready in this PR and must be approved and applied as part of the controlled release.

Production rollout remains gated by hotfix PR #45 first, then this PR, then the rider-photo Storage policy migration, followed by Cloudflare Pages deployment. Branch Preview is not safe for data-entry testing because its current environment variables point to Production Supabase. Do not use Preview to submit orders.


### Fresh staging smoke rerun (2 January 2027)

The isolated CI fixture was reset and re-seeded on staging only before the latest real Auth/Data API/Realtime smoke run. Legacy staging Auth identities were preserved because deleting them triggers protected order-field updates; no production data or schema was changed.
