# Multi-branch implementation: safe execution plan

Status: foundation audit and contract test preparation. No production changes.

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
- Add branch_id to the login and silent-resume contract; scope active-session lookup, stale-session reclaim, previous-shift lookup and all shift-copy queries to that branch.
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
