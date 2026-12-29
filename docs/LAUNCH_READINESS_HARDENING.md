# Get Order: multi-branch and menu-size hardening

## Implemented on the isolated release branch

- Branch-aware staff login discovers active outlets after PIN verification and starts/resumes a session bound to one branch.
- Each outlet keeps independent session snapshots for menu, deals, delivery areas, theme and costing/inventory.
- Riders, rider-area assignments, portal sessions, order visibility and dispatch are scoped to the selected branch. Dispatch fails closed when branch context is ambiguous.
- A session cannot be reassigned to another branch after QR issuance. The first shift for each new outlet gets fresh QR and rider secrets rather than inheriting the default outlet's credentials. Settings branch switching uses a confirmed server logout and the branch-aware login flow, and blocks while open/unpaid orders or customer requests remain.
- Historical rider-to-branch backfill uses order history only when it identifies one branch. It never guesses the branch for ambiguous profiles.
- Menu items can have up to 12 custom options. Small/Medium/Large are the initial defaults; each option has its own server-priced amount, description, availability and recipe multiplier.
- Customer cart lines, order snapshots, counter cards, kitchen display and printed tickets preserve the selected option.
- The order RPC validates that the option belongs to that item and session, recomputes the unit price from Postgres, and refuses orders without a required option. The browser-supplied price is ignored.
- New staff shifts clone option rows into the new session so an outlet can edit its own prices independently.
- Rider photo upload/update/delete Storage policies now use a narrowly scoped predicate tied to the authenticated rider portal session; restaurant staff cannot upload into or delete a rider's private photo folder.
- Runtime dependencies are upgraded to patched releases: Color Thief 3.5.0, jsPDF 4.2.1, React Router 7.18.8, Vite 8.4.6 and plugin-react 6.4.0. Cloudflare Pages uses the pinned Node 22.24 runtime.
- Inventory usage applies the multiplier saved in the immutable order snapshot. Staff must set realistic multipliers against the configured base recipe.

## Release order

1. Apply the live branch-switch guard.
2. Apply the Foodpanda-style branch isolation migration.
3. Apply the rider-photo Storage ACL migration.
4. Apply menu variants, shift cloning and Realtime replica-identity migrations.
5. Apply the branch-specific QR/rider-secret correction after the branch-aware login function is in place.
6. Run PostgreSQL regressions, npm audit, build/release checks and live staging Auth smoke.
7. Review the draft pull request and only then consider production rollout on Cloudflare Pages.

## Current verification status

- The 29 Dec 2026 staging smoke passed before the rider-photo ACL migration was added; a fresh full staging smoke is currently being rerun against that final Storage policy change.

## Not approved or not yet verified

- Branch subscription limits and additional-branch pricing have not been set; no commercial entitlement was invented.
- Variant-level profitability is not yet a separate report. The current profitability indicator is hidden for option-enabled items because it reports the base recipe only.
- Variant inventory uses the configured recipe multiplier. A restaurant must enter the correct multiplier for each size; the system cannot infer actual ingredients or food cost.
- Thermal printer hardware, physical buyer phones, formal load testing and third-party penetration testing still need acceptance testing.
- Production Supabase schema/data and the Cloudflare production site have not been changed by this work branch.
