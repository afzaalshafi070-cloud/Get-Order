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
