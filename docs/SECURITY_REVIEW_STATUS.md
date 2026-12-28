# Get Order: Read-Only Security Review Status

Last reviewed: 27 December 2026

## Scope and safety

This is a read-only inspection record for the production Supabase project. No production data, RLS policies, grants, functions, Auth settings, secrets, or application configuration were changed during this review.

This document is not a penetration-test report and does not certify tenant isolation.

## Findings observed

- All 49 tables in the exposed `public` schema currently have Row Level Security enabled.
- The inspected table policies predominantly scope staff access through `is_staff_for_session(session_id)`, customer access through the authenticated user's customer-access record and table/session identity, and rider access through the authenticated user's rider-access record and session/area.
- The orders policy restricts reads to staff for the session, the matching customer/table identity, or an authorized rider for the delivery area. Staff updates are session-scoped.
- The application hooks inspected scope Counter order and alert reads/realtime subscriptions by session ID, and menu reads/realtime subscriptions by session ID. Customer ordering and payment actions are primarily routed through dedicated RPCs. Rider actions use portal-token RPCs.
- The inspected helper functions `is_staff_for_session`, `is_customer_for_table`, and `is_rider_for_session` compare access records to `auth.uid()` and require an active session. The staff helper also checks a recent heartbeat. Their SECURITY DEFINER status is intentional for RLS helper lookups, but remains part of the privileged-function review surface.
- The current Security Advisor reports 133 authenticated-callable SECURITY DEFINER function warnings, anonymous-sign-in related warnings, and leaked-password protection disabled. These are review findings, not proof that each function is exploitable. Each function and its caller/authorization contract needs individual review before any grants are changed.
- Several sensitive/internal tables have explicit deny-all policies for API roles. Preserve these restrictions unless a specific application access requirement is proven.

## Tenant-isolation drill status

**Blocked: no isolated free test target is currently available.**

The Supabase project currently has no development branches. Creating a branch can incur compute charges, so no branch or new project was created. Production was not used for synthetic cross-tenant writes or destructive tests.

The two-tenant drill in [BACKUP_RESTORE_AND_TENANT_ISOLATION_DRILL.md](./BACKUP_RESTORE_AND_TENANT_ISOLATION_DRILL.md) remains unrun. A safe test target is required to prove positive and negative access, including Realtime, Storage, customer, staff, rider, payment, and admin RPC boundaries.

## Required next steps

1. Confirm a separate Supabase project/restore target that is isolated from production and available at no cost, or explicitly approve a quoted cost before any paid resource is created.
2. Load only synthetic Tenant A and Tenant B data into that isolated target.
3. Test both allowed access and denied cross-tenant access using separate staff, customer, and rider identities.
4. Verify Realtime and Storage boundaries separately; UI visibility is not authorization evidence.
5. Review SECURITY DEFINER RPCs in groups by purpose and verify authorization inside each function before considering any ACL changes.
6. Re-run Supabase Security Advisor after any approved remediation and regression-test the affected flows.

## Explicit limitations

- No independent penetration test has been performed.
- No cross-tenant negative test has been completed in this review.
- No backup/restore drill has been completed.
- No claim is made that the 133 SECURITY DEFINER warnings are 133 vulnerabilities.
- No production security setting or database policy was changed.

## Expanded read-only review (27 December 2026)

### SECURITY DEFINER inventory

- PostgreSQL currently reports 198 SECURITY DEFINER functions in the public schema; all 198 have a function-level `search_path` setting.
- The live advisor reports 133 of these callable by `authenticated` and 3 callable by `anon`. This count is an exposure inventory, not a vulnerability count.
- The three anonymous-callable functions are `get_platform_branding()`, `get_subscription_price_info()`, and `rider_public_brand(text)`. Their current return payloads are public-facing branding/pricing and restaurant branding. Keep them public only while those exact response fields remain non-sensitive.
- The shared `_admin_assert(text)` helper checks the configured admin key, authenticated user/IP rate limits and rejects mismatched keys. It is revoked from direct API-role execution. The inventory found 37 authenticated-callable admin RPCs invoking this helper. Continue checking every admin RPC implementation and any overload separately; the presence of an admin-key parameter alone is not proof of protection.
- The wider set of authenticated-callable SECURITY DEFINER functions includes customer QR/secret flows, rider token/PIN flows, staff tab-secret flows, staff-access helper functions, and public read-only data endpoints. These are not interchangeable. Review each function's actual authorization path before changing grants.

### Storage exposure requiring an owner decision

All four Storage buckets are configured public: `menu-photos`, `payment-qr`, `restaurant-logos`, and `rider-photos`. Public menu images, restaurant logos, and payment QR images are consistent with the current customer-facing design. However, the rider photo bucket also has a public-read policy, which means anyone who obtains a rider photo URL can view that image without a logged-in rider/staff session.

This may be intentional for public rider/profile display, but it is a privacy decision, not just a technical setting. Do not switch the bucket to private until every UI use of rider photo URLs is mapped and tested; doing so could break existing rider/customer views. If rider photos are intended to be private, a separate signed-URL design and migration plan is needed.

### CI evidence

The GitHub Actions `Release checks` workflow ran for the security-review documentation commit and completed successfully. Both the `release-check` job and isolated PostgreSQL `payment-sql-regression` job passed. This validates the configured release checks and payment/delivery SQL regression suite on its isolated test database. It does not substitute for the two-tenant RLS, Realtime, Storage, and Auth isolation drill.

### Remaining verification

- The 2-tenant isolation drill remains blocked until a separate no-cost isolated Supabase target is confirmed.
- The public-read status of rider photos needs an owner decision before any change.
- The 133 authenticated-callable SECURITY DEFINER warnings need function-by-function review, not a blanket revoke.
- Leaked-password protection remains disabled. Enabling it may affect account creation/password flows and requires a separate controlled decision and regression test.



### Admin-key handling and legacy destructive RPC

- The current Admin Panel stores the admin key in browser `sessionStorage`, not in the frontend bundle or URL. This reduces persistence but does not make the key invisible to browser DevTools or same-origin scripts.
- The frontend submits the key as the `p_admin_key` argument in HTTPS Supabase RPC request bodies. Treat request payloads, HAR exports, browser diagnostics, and same-origin XSS as possible exposure paths. HTTPS protects transport, not a compromised browser.
- The inspected `_admin_assert(text)` helper validates the submitted key against the server-side setting and applies rate limiting. This is a shared secret-based admin boundary, not a separate admin user identity or MFA.
- The database still contains the legacy `admin_delete_restaurant(text,text)` SECURITY DEFINER RPC. Its implementation performs hard-delete operations and suppresses some related-delete errors. Repository change history says the current Admin Panel no longer calls this legacy RPC; the panel uses separate archive/restore and permanent-delete paths. The legacy RPC remains a high-impact callable surface and should be reviewed for execute grants and exact current callers before any ACL or function change. No grant or function was changed in this review.
- Older checklist wording that said the admin key was absent from network requests or invisible in DevTools was inaccurate and has been corrected in the repository documentation.


### Focused authorization follow-up (27 December 2026)

A further read-only pass checked current function definitions and exact API-role execution grants for selected high-impact and customer-facing RPCs:

- `admin_verify_key(text)` is executable by authenticated callers only. It requires a non-null `auth.uid()`, applies per-UID and available client-IP rate limits, compares the submitted key server-side, and returns only a success/failure result. It does not return the stored key.
- `_admin_assert(text)` is not directly executable by anon/authenticated API roles. It checks the configured admin key and rate-limit buckets. Even if client-IP metadata is unavailable, the authenticated UID bucket remains in use.
- The legacy `admin_delete_restaurant(text,text)` remains executable by authenticated callers, but its body calls `_admin_assert` before destructive work. It attempts multiple related deletes inside exception-swallowing blocks, then writes a success audit entry. This means a partial deletion could potentially be reported as success if one or more child deletes fail. It is not called by the current Admin Panel according to repository history. Do not revoke or rewrite it until all deployed clients and migration history are checked; mark it as a high-priority legacy cleanup candidate.
- `dispatch_delivery_order(uuid,integer)` is callable by authenticated callers and checks `is_actor_for_order(order_id)`. The helper accepts either the order-owning customer UID or an actor for that order's session. Therefore, an authenticated customer who owns an order can invoke the dispatch path for their own order. The check prevents a random cross-tenant order ID from passing, but customer-triggered dispatch is a product/workflow permission, not a staff-only control. Confirm intended behavior before tightening it.
- `customer_active_promo(uuid)` is callable by authenticated callers and returns only the promo text, image URL and update timestamp for a supplied session UUID. It is not independently bound to a QR secret or customer/table membership. Treat promo fields as public display content and never place private data in them.
- `rider_set_duty_status(uuid,text)` currently has no EXECUTE grant for anon or authenticated in the live catalog, so this particular overload is not directly exposed through those API roles.
- `rider_public_brand(text)` is intentionally executable by anon and authenticated and returns only restaurant ID/name/logo/theme through an internal helper that is not itself API-executable.

**No production changes were made.** This pass did not test two-tenant runtime isolation. These findings are authorization-contract and legacy-maintenance notes, not proof of an exploitable cross-tenant breach.


### Function-by-function review: admin, staff, customer and delivery RPCs (27 December 2026)

A further read-only sample reviewed current live definitions and API-role grants:

- The sampled admin RPCs for settings, activation codes, restaurant/branch management, subscription payment review, plan updates, payment accounts, audit logs, and review moderation are all executable by authenticated but not anon. Each inspected implementation calls _admin_assert(p_admin_key) before privileged work. This supports the current shared-admin-key boundary, but it does not replace review of the remaining overloads and does not provide MFA or per-admin identity.
- admin_list_restaurants(p_admin_key) is not a pure read: it also recalculates overdue/grace/sold-out plan states before returning the list. It is admin-key protected, but this side effect should be understood when diagnosing plan-state changes.
- admin_permanent_delete_restaurant(text,text,text) checks the admin key and requires the supplied confirmation ID to match the restaurant ID before deleting related records. A current frontend caller was not found by repository code search; the function remains a high-impact callable RPC and should stay behind the admin-key check. This review did not execute it.
- admin_review_payment_request(...) requires a pending request, an allowed approve/reject action, a minimum transaction reference for approval, and customer_confirmed = true before approval processing. This is a useful second-party confirmation gate; manual staff/admin verification is still not an automated payment gateway.
- _payment_staff_restaurant_ids() returns restaurant IDs only for rows in staff_access whose user_id equals auth.uid(). With no authenticated UID, the equality yields no matching staff rows. Its authenticated execute grant is therefore consistent with its helper role.
- assert_staff_for_session(uuid,text) requires a non-null authenticated UID, an active session, and a matching staff_access row. A null/blank tab secret does not bypass the staff identity check; it only omits the additional tab-secret comparison.
- The inspected customer payment RPC customer_begin_online_payment(...) first validates the customer/session/table through _payment_assert_customer, then loads the order through _payment_load_customer_order, checks that the payment method belongs to the same restaurant and is enabled, and serializes payment changes with row locks.
- customer_bind_order_token(...) requires a non-null UID and only binds a token to an order matching the supplied session/table and the same customer_user_id.
- customer_bootstrap(...) requires an authenticated UID plus a valid active-session QR secret, then records customer access for that UID and table. The QR secret is a bearer capability, so it must remain protected from unintended disclosure.
- customer_create_alert(...) does not require a signed-in customer UID, but it requires the active session's QR secret, restricts alert types to waiter/water/bill, and applies a per-table rate limit. This is consistent with guest QR service requests; the QR secret and rate limiter are the authorization controls for this public customer action.
- brand_delivery_areas, brand_delivery_brand, and brand_delivery_resolve require the restaurant's delivery QR brand secret. The resolve function returns the QR secret only after the caller already supplied a matching secret. Treat these endpoints as bearer-QR flows and keep QR secrets out of unrelated logs or public diagnostics.
- The inspected cost/profit RPCs check that the caller is staff for the menu item's/session's restaurant before invoking internal calculation helpers.

### Rider-photo URL use review

The current RiderApp.jsx uploads rider profile photos to the public rider-photos bucket and displays the current photo in the rider's own profile-edit preview. Repository search did not establish a customer-facing or counter-facing use of rider photos. This narrows the known use but does not prove there are no indirect consumers, older deployed clients, or externally shared URLs. The bucket remains public and unchanged. Before making it private, map every photo_url consumer across the repository and confirm whether riders need their own photo to be visible to customers or counter staff.

### Current CI and Cloudflare deployment verification

- GitHub Actions Release checks for commit ca41a8334c2f9d2ca955986e7906213704c25fa2 completed with conclusion success.
- Cloudflare Pages production deployment 51ea8fc0 for the same commit completed all stages, including build and deploy, with status success.
- This was a documentation-only commit. No frontend behavior or production database was changed by this review update.


### Customer, inventory and rider RPC review (27 December 2026)

Additional live definitions and authenticated/anon grants were inspected read-only:

- The customer order RPC validates an authenticated UID and a matching customer_access row for the exact session/table. It validates item/deal IDs against that session, reads authoritative names and prices from database rows (rather than trusting client-supplied prices), limits item count and quantity, applies an order rate limit, and computes tax/delivery totals server-side. The location wrapper validates coordinate ranges and only updates the newly created order owned by the same UID.
- Payment/customer helper chain _payment_assert_customer and _payment_load_customer_order requires an authenticated customer_access session/table and loads only orders in that session owned by auth.uid(). The inspected payment status, bill request, payment claim and delivery PIN RPCs use this chain before returning or changing order-specific data.
- Customer review submission requires an authenticated user, valid active QR session, customer_access for the exact table, and an exact served order owned by that user. Rider rating similarly requires the order to belong to the user, have an assigned rider, and be served; duplicate rider ratings are blocked by the order uniqueness constraint.
- customer_order_rider_public is called by CustomerPortal.jsx and its result is rendered on the delivery tracking card. It returns rider contact/profile fields and the order's rider coordinates only after matching the order to auth.uid(). This confirms rider photos are intentionally displayed to the assigned customer. Therefore the public rider-photos bucket currently supports a real customer-facing feature; do not privatize it without a signed-URL migration and compatibility test. Public access still means anyone holding a photo URL may view that image.
- The inspected stock/profit RPCs enforce staff membership for the exact session. deduct_stock_for_order rejects direct calls unless invoked from a trigger context.
- Rider portal login validates the restaurant link, active rider, PIN hash and authenticated UID, rate-limits failures by restaurant and IP where available, and issues a random portal token stored as a hash. Resume/list/accept flows bind that token to the authenticated UID, rider and restaurant; the order list is limited to orders assigned to that rider.
- rider_claim_order validates rider access for the supplied session/area and checks that the order belongs to that session and is a delivery order before claiming it. rider_mark_delivered_impl verifies the order is assigned to the supplied rider before marking it delivered.
- A legacy RPC rider_mark_delivered(order_id,rider_id) additionally permits a staff user for the order's session to invoke the implementation for its assigned rider without a customer PIN. Repository code search found no current frontend caller (only its historical SQL definition). Treat this as a legacy staff override candidate, not a confirmed exploit. Do not revoke or alter it until historical clients and operational expectations are checked.
- dispatch_waiting_deliveries first requires an actor on at least one active session belonging to the restaurant, then its internal implementation scans unassigned deliveries across all active sessions for that restaurant. Each actual dispatch calls dispatch_delivery_order, which rechecks actor authorization for the specific order. This per-order recheck limits cross-session dispatch, but the outer restaurant-wide scan can encounter sessions the initiating staff member cannot act on and should be tested against multi-branch staff/rider roles before any change. No production dispatch was run during this review.
- list_my_subscription_payments requires an authenticated user and exact staff_access row with matching tab secret before returning the restaurant's subscription requests. list_active_payment_accounts is authenticated-only (not anon) and returns active platform payment-account records; its intended visibility should remain limited to authenticated application flows.

These are code/authorization-contract findings, not adversarial runtime proof. No production database, grants, policies, storage settings, data, or secrets were changed.


### Legacy rider RPC authorization candidates (27 December 2026)

Two additional rider RPCs need hardening review before they can be considered safe for continued direct API use:

- rider_claim_order(order_id, session_id, area_name) is authenticated-callable and checks that auth.uid() has rider access for the caller-supplied area name and that the order belongs to the supplied session. However, it does not compare the order's own area_name with the authorized rider area. A rider with area-scoped access could supply their allowed area while targeting another area's delivery in the same session. This is a confirmed authorization-contract gap in the live function definition. Repository code search found no current frontend caller; the current Rider Portal uses portal-token-based list/accept flows instead. Treat as a high-priority legacy RPC hardening candidate. No production grant/function was changed.
- rider_mark_delivered(order_id, rider_id) is authenticated-callable and allows either the assigned rider identity/session or a staff user for the order's session to invoke completion. The internal implementation checks that the supplied rider is the order's assigned rider, but the staff branch does not require the customer PIN. Repository code search found no current frontend caller. Treat as a legacy staff override that needs an explicit operational decision and caller-history check before revoking or changing it.

The area-scope finding is based on the current live function body and grants, not a synthetic exploit test. No customer or rider data was accessed or modified to test it. Recommended safe remediation, if the legacy RPC must remain available, is to compare the order's normalized area_name against the rider_access row for auth.uid() and the supplied session, or retire the RPC after confirming no supported client depends on it. Any production change requires a reviewed migration and regression test for the current rider portal.


### Multi-branch staff scope review (27 December 2026)

A read-only review of the live staff authorization helper and payment/delivery RPCs found a possible branch-boundary issue that needs a product-permission decision:

- assert_staff_for_session(session_id, tab_secret) proves the caller is an authenticated staff user for the supplied active session. It does not itself grant or check branch-wide permissions.
- After that check, staff_list_payment_claims filters by restaurant_id, not the authenticated session or branch_id. It therefore returns recent payment claims for all branches belonging to that restaurant.
- staff_review_payment, staff_get_delivery_pin, and staff_issue_delivery_pin similarly accept an order from any session with the same restaurant_id as the caller's authenticated staff session. The latter two can expose or issue a delivery PIN for another branch's order.
- By contrast, staff_mark_order_paid requires the order's session_id to equal the supplied session_id, so that particular cash-payment RPC remains session-scoped.

This is a confirmed difference in the live authorization scope, but not yet a confirmed vulnerability: the product may intentionally treat every staff login as restaurant-wide across branches. If staff are meant to be branch-restricted, the three cross-session RPCs and payment-claims listing need branch/session authorization checks and regression tests. Do not tighten them until the intended branch permissions and Counter Dashboard workflow are confirmed. No production changes or cross-branch data access tests were performed.

### Latest verification (27 December 2026)

- GitHub Actions Release checks for commit 0327433fff00365b87d387d996809b238dce7dcb completed successfully (run 52061770633).
- Cloudflare Pages production deployment e8a67510 for the same commit completed queued, initialize, clone, build, and deploy stages successfully.
- The latest deployment was documentation-only. No frontend behavior or production database was changed.


### Branch model clarification and reclassification (27 December 2026)

Further read-only inspection of the live schema and current frontend changed the interpretation of the earlier cross-branch finding:

- There is no branch identifier or branch-role mapping on staff_access. Staff authorization is attached to an active session, while sessions carry branch_id.
- The application exposes all active restaurant branches to an authenticated staff session through SettingsCenter and lets that staff session request a branch change through staff_set_current_branch.
- The live sessions_one_active_branch_idx enforces one active session per restaurant/branch pair. The staff login routine inspected selects the latest active session for the restaurant; it does not accept a branch ID as part of login.
- The Counter Payment Queue intentionally calls restaurant-wide payment-claim and review RPCs. The UI submits the current session ID, while the live RPCs use restaurant_id to resolve orders across sessions. The same restaurant-wide pattern exists in rider management (list/regenerate links), matching the current product's restaurant-level staff controls.
- Existing SQL payment regression tests verify separation between different restaurants, but do not currently prove isolation between two branches of the same restaurant.

Conclusion: cross-branch access is confirmed in the implementation, but it is not currently a confirmed vulnerability because the product has no branch-restricted staff role model and its UI exposes restaurant-wide branch/rider/payment management. Do not change these RPCs to session-only without first designing branch-specific staff permissions; doing so could break the central payment queue and rider operations. The unresolved product/security gap is that branch-level staff isolation is not implemented or tested as a supported feature.

Additional implementation note: staff_set_current_branch updates sessions.branch_id, but the SettingsCenter handler only displays a success message and does not refresh its in-memory session object. Repository code search found no clear frontend consumer of session.branch_id outside branch settings, so the actual operational effect of branch switching remains insufficiently demonstrated. Do not claim branch switching is fully verified. A dedicated two-branch fixture test is needed before treating branch behavior as production-ready.

### Cloudflare repository metadata clarification (27 December 2026)

Cloudflare deployment metadata still displays the former repository name Table-Order. GitHub's repository API resolves that old repository path to the canonical repository afzaalshafi070-cloud/Get-Order with the same repository ID. This is consistent with a repository rename/redirect, not evidence that Cloudflare is deploying a different codebase. The deployed commit hash matches the canonical repository commit.

### Latest verification (27 December 2026)

- GitHub Actions Release checks for commit 9c2aaf9b4cb8ef5db72669f73124775b71cbc0ec completed successfully (run 52061971121).
- Cloudflare Pages deployment c142dd7b for the same commit completed successfully.
- This deployment contains documentation only. No frontend behavior, database function, grant, policy, or production data was changed.


### Inventory and stock RPC review (27 December 2026)

Read-only inspection of the live inventory/recipe functions found the following controls:

- record_purchase and record_stock_adjustment require an authenticated staff identity for the exact active session and require the raw-material row to belong to that same session. They lock the material row before changing stock and write an inventory_log entry.
- get_low_stock_alerts scopes its result to raw_materials.session_id matching the authorized session.
- calculate_recipe_cogs resolves the menu item's session and checks the caller is staff for that session before returning costing data.
- deduct_stock_for_order rejects direct calls outside trigger context. Its trigger wrapper only invokes it when an order transitions into served/completed; the implementation filters recipe materials to the order's session and uses inventory_log reference IDs to prevent repeat deductions.
- The menu-stock trigger decrements item stock on order insert, restores it on first cancellation, and rejects an order when tracked menu stock is insufficient. Ingredient stock deduction occurs on the served/completed transition.

No obvious cross-session inventory read/write path was found in these reviewed functions. No stock values, orders, or inventory logs were changed during this review. The SQL test suite and production trigger behavior still need isolated runtime testing for inventory-specific edge cases; this was a source/function review, not a live write test.


### Staff PIN login and rate-limit boundary review (27 December 2026)

The live function ACLs and definitions confirm the intended rate-limit boundary is enforced:

- staff_login is the authenticated-callable entry point. It checks per-user and, when available, per-IP rate-limit buckets before attempting the PIN login.
- Only INVALID_PIN failures increment the counters. The per-user bucket is configured for five failures in 15 minutes; the restaurant/IP bucket for 30 failures in 15 minutes.
- _staff_login_unratelimited is not executable by anon or authenticated roles; its ACL grants execution only to postgres and service_role. rate_limit_blocked and rate_limit_record_failure are likewise not directly callable by API roles.
- Successful login clears only the successful user's failure bucket, not the shared IP bucket.
- rate_limit_client_ip is callable by API roles and returns the request's forwarded IP value or 'unknown'. The IP bucket is therefore a secondary control; its reliance on the platform-provided forwarded header should be confirmed against the deployment's trusted proxy behavior. The per-user bucket remains enforced independently.

No PIN attempts, account logins, or rate-limit counters were generated or changed during this review.



### Legacy rider RPC origin and deployment verification (27 December 2026)

Further source-history and live-definition checks confirm:

- The repository contains the legacy `rider_claim_order(order_id, session_id, area_name)` definition in `supabase/PHASE1_RIDER_FOUNDATION.sql`. Exact code search finds this migration as the sole repository occurrence; no current frontend caller was found. The live helper `is_rider_for_session` accepts either the exact supplied area or the special `__all__` assignment, but the legacy claim RPC still does not compare the order's own `area_name` to the rider's stored area assignment. The area authorization-contract gap therefore remains.
- The current `rider_mark_delivered(order_id, rider_id)` live overload is authenticated-callable and includes a staff-session override without a customer PIN. Its internal implementation verifies that the specified rider is assigned to the order. The repository's rider foundation migration contains a separate legacy implementation based on `assigned_rider_id`; this reinforces that the function has evolved across generations. No current frontend caller was found. Do not revoke or rewrite either path until historical-client support and intended staff completion policy are confirmed.
- `admin_delete_restaurant(text,text)` remains authenticated-callable and admin-key protected, but its child DELETE statements each swallow all exceptions before recording a success audit row. This can create a misleading success result after partial deletion. No production call was made. Treat as a high-priority legacy cleanup candidate after dependency and audit-history review.
- Live ACL inspection confirms all three functions above are executable by `authenticated`, not by `anon`. This does not remove the authorization and correctness concerns described above.

Deployment verification:
- GitHub Actions Release checks for commit `29d10c88fda9dc985f548e1b828de7a3da3fad3c` (run `52063057011`) completed successfully.
- Cloudflare Pages production deployment `0ae49a83` for that exact commit completed queued, initialize, clone, build, and deploy stages successfully.
- This report update is documentation-only. No production database function, grant, policy, storage setting, customer/rider record, or frontend behavior was changed.



### Rider self-service area assignment authorization (27 December 2026)

A further review of the live rider profile and dispatch functions found a higher-priority authorization concern:

- `rider_portal_update_profile(p_portal_token, ... p_primary_area ...)` is executable by authenticated users. It validates the portal token against `rider_portal_sessions` and the current `auth.uid()`, so it is bound to that rider's portal session.
- However, it accepts the caller-supplied `p_primary_area` without checking that the area was assigned or approved by restaurant staff. It updates the rider's `primary_area`, deletes the rider's existing `rider_area_assignments`, and inserts the newly supplied area as that rider's assignment.
- Live dispatch selection in `pick_fair_rider(restaurant_id, order_area, ...)` uses `rider_area_assignments` to choose available riders for an order's area. Consequently, a rider who can edit their own profile may replace their approved area with another restaurant area and become eligible for deliveries in that area. This is a confirmed self-service authorization boundary weakness in the current implementation; no real rider profile or assignment was modified to test it.
- This is separate from the legacy `rider_claim_order` supplied-area mismatch. The current portal's normal dispatch path uses the assignment table, so hardening only the legacy RPC would not address the self-service area reassignment path.
- Recommended remediation: make rider profile edits update contact/profile fields only. Area assignment changes should be performed by an authenticated staff/admin workflow that validates the requested area against the restaurant's configured delivery areas. Preserve existing rider profile UI where possible; avoid changing the locked customer portal. Add regression tests proving a rider cannot change their own area assignment and can only receive orders for staff-approved areas.
- Do not deploy a database change until the existing Rider Portal profile workflow and staff area-management workflow have been mapped and a regression migration is prepared.

Additional registration ACL check:
- `rider_complete_registration` is not executable by anon or authenticated API roles (service_role only), so its lack of an internal auth.uid() check is not directly exposed through the public client API.
- `rider_register_with_invite` is authenticated-callable and requires a non-null auth.uid(), a valid unrevoked unused unexpired invitation, and consumes that invitation after rider creation. Its invite token remains a bearer secret and must not be logged or exposed.


### Rider area workflow mapping and remediation design (27 December 2026)

Read-only review of the current frontend and live database definitions clarifies how area assignment is currently managed:

- Rider Portal `src/pages/RiderApp.jsx` exposes an editable `Primary area` field in the rider's My Info form and submits it as `p_primary_area` to `rider_portal_update_profile`. This is the exact self-service entry point behind the confirmed authorization weakness.
- The live profile RPC validates the rider's portal token and current authenticated UID, but then writes the submitted area to `riders.primary_area`, deletes all existing `rider_area_assignments` for that rider, and inserts the submitted value. Token ownership therefore protects the rider account but does not establish staff approval for the area.
- Counter Dashboard `src/components/RiderFoundationPanel.jsx` creates riders through `staff_create_rider`. Its current `Primary area (optional)` field is free text. The live staff creation RPC verifies the staff session and creates the initial `rider_area_assignments` row. The panel lists riders and can set duty, regenerate/delete rider links, and deactivate riders, but it has no staff control for editing a rider's area after creation.
- The database has two separate configured-area sources: `delivery_areas` is session-scoped (`session_id`, `name`), while `branch_delivery_areas` is branch-scoped (`branch_id`, `restaurant_id`, `area_name`, `charge`). The current rider creation form does not load either source; it accepts arbitrary text. The product's intended routing scope must therefore be resolved before adding a staff reassignment control, especially for multi-branch restaurants.
- `rider_area_assignments` has RLS enabled with a deny-all policy for authenticated direct table access. Area changes are expected to pass through trusted SECURITY DEFINER RPCs.

Safe remediation design, not yet applied:

1. Keep the existing Rider Portal profile RPC signature temporarily for deployed-client compatibility, but ignore `p_primary_area` and leave both `riders.primary_area` and `rider_area_assignments` unchanged. The rider can continue editing name, phone, WhatsApp, photo, bike number, and email.
2. Remove or render the rider-side Primary area field read-only so the UI does not imply that a rider can change an assignment. The displayed value remains the staff-approved area.
3. Add a staff-only area-assignment RPC after resolving the source of truth: for a branch-scoped workflow, validate against `branch_delivery_areas` for the rider's restaurant and the staff-selected branch; for a session-scoped workflow, validate against `delivery_areas` for the exact authorized session. Do not accept arbitrary free text.
4. Update the Counter Dashboard rider management UI to present only configured/approved areas and invoke that staff RPC. Preserve the current Rider Portal layout and customer portal design.
5. Add regression coverage for: rider attempting to submit a different area (must not change `riders.primary_area` or assignments); rider attempting null/blank area (must not clear assignments); staff assigning a configured area (allowed); staff assigning an unconfigured or another restaurant/branch area (rejected); dispatch selecting only riders whose staff-approved assignment matches the order area; existing rider profile contact edits and login/resume remaining functional.

Open design blocker before implementation: the live schema supports both session-scoped and branch-scoped delivery areas, while rider assignment rows currently store restaurant_id but no branch_id or session_id. Choosing one scope without mapping existing production data and dispatch behavior could silently change multi-branch routing. No production data was queried beyond schema/function definitions, and no rider profile, assignment, or order was modified.

No frontend, database function, grant, policy, or production data was changed during this mapping. This section is documentation-only.


### Branch-level rider assignment decision and live-data validation (27 December 2026)

The requested authorization model is branch-level. Further read-only inspection found an important distinction that changes the safe implementation:

- Customer checkout and delivery pricing currently use session-scoped `delivery_areas`. `CustomerPortal.jsx` reads those rows for the selected session, and the existing delivery settings panel edits them. These rows must remain in place; replacing them with branch rows would change customer checkout behavior.
- Every order belongs to a session, and each session has `branch_id`. Dispatch currently resolves the order's restaurant but discards its session branch before calling `pick_fair_rider(restaurant_id, area_name, allow_fallback)`. This is the point where branch scope must be carried into rider selection.
- The live `branch_delivery_areas` table is not yet a complete source of truth: it currently contains only two rows for one branch. The other branch has no rows there. It is unsafe to switch all dispatch to that table today.
- The current live data has two branches with session-scoped delivery-area rows. Both branches currently use the same two area names and matching charges (100 and 150) across their sessions. There is one legacy session without a branch ID. This supports a safe branch mapping for current configured sessions, but does not justify silently changing the customer-facing delivery-area source.
- The live rider and rider-area-assignment tables currently contain zero rows, so no existing rider assignments need backfilling. This is a read-only count; no rider or order data was changed.

Approved implementation architecture:

1. Keep `delivery_areas` as the checkout/pricing source, preserving all customer portal behavior.
2. Scope each rider assignment by `branch_id`. A staff-only RPC should return distinct area names configured in the staff session's branch (from that branch's sessions' `delivery_areas`) and should only accept assignments that exist in that branch.
3. Add a staff-only assignment RPC that verifies `assert_staff_for_session`, confirms the rider belongs to the same restaurant, confirms the selected branch matches the staff session, and validates the area against that branch's configured session areas.
4. Update rider dispatch to obtain `orders.session_id -> sessions.branch_id` and only select an active rider with an exact matching `branch_id + area_name` assignment. Do not use the old cross-branch/unassigned-rider fallback for branch-scoped delivery. If an order has no area, selection may be limited to riders assigned to that same branch, never another branch.
5. Keep the existing `rider_portal_update_profile` signature for deployed-client compatibility, but ignore the rider-supplied `p_primary_area`. Continue saving contact/profile fields. Make the Rider Portal area display read-only. Staff controls remain the only way to assign or change a rider's branch/area.
6. Update Rider Foundation staff UI to choose from the staff branch's configured area list rather than free text. A session with no `branch_id` must not silently receive a branch assignment; it needs explicit branch linkage before branch-scoped rider dispatch is enabled.

Required regression cases before production rollout:

- Rider submits a different, blank, or null `p_primary_area`: profile details save, but approved assignment and `riders.primary_area` remain unchanged.
- Staff assigns an area configured in the staff session's branch: succeeds.
- Staff attempts an area from another branch, a different restaurant, or an unconfigured area: rejected.
- Rider assigned to Branch A is never selected for Branch B orders, even if the area names are identical.
- Rider assigned to a configured area is selected for matching orders in their branch.
- Order with no area can only select a rider assigned to that same branch.
- Existing rider portal login, session resume, profile contact edits, delivery acceptance, and delivery completion remain unchanged.
- Customer checkout area list, delivery charges, QR delivery flow, and existing session-level area settings remain unchanged.

No SQL migration, database function, table, policy, rider assignment, order, or frontend file was changed as part of this decision. The next implementation must be developed and regression-tested as a single coordinated database + frontend change. Production rollout remains blocked until the legacy session with no branch is handled and the branch-aware dispatch tests pass. This is a deliberate safety gate, not a request to redesign the customer portal.
### Final rider-dispatch implementation verification (27 December 2026)

The current live PostgreSQL definitions were fetched directly and compared with the repository's active rider UI:

- dispatch_delivery_order_impl(uuid, integer) currently loads the order, resolves only restaurant_id from its session, and calls pick_fair_rider(restaurant_id, order.area_name, true). It does not pass sessions.branch_id to rider selection.
- pick_fair_rider(text, text, boolean) currently permits a rider with no area-assignment rows to be selected as a fallback, and its matching is restaurant-wide. This confirms that simply adding a branch field to the assignment table would not be sufficient; both dispatch and rider selection must be changed together.
- rider_portal_update_profile(...) still accepts the rider-supplied p_primary_area, updates riders.primary_area, deletes existing assignments, and recreates an assignment from that supplied value. The vulnerability remains active until the database function is safely replaced.
- staff_create_rider(...) currently accepts arbitrary p_primary_area text and creates the initial assignment without checking that the area is configured for the staff member's current branch. Staff reassignment is not yet implemented.
- The current Rider Portal and Counter Dashboard still expose editable/free-text area inputs. These frontend controls must not be independently changed before the matching database RPCs are ready, because doing so could clear or desynchronize live assignments.

The latest documentation-only commit 8ad8e595d696c4bab2321aad310cab6de9674960 was rechecked in Cloudflare Pages. Deployment 3f951bbb completed both build and deploy stages successfully. No Vercel status was used.

Implementation remains intentionally unstarted at the production database boundary. The available environment does not have the Supabase CLI installed, and there is no local repository checkout in which to run the required supabase migration new workflow or a local migration/test cycle. No attempt was made to bypass that migration workflow with a hand-invented production migration. No application files, production functions, grants, policies, rider records, assignments, or orders were changed in this pass.
### Legacy branchless session follow-up (27 December 2026)

The branch-mapping decision has now been completed with an explicitly authorized, narrowly scoped production data update:

- Created the active default branch `Main Branch` for restaurant `midnight-cafe`.
- Linked the one active Midnight Cafe session (`40a5f431-c352-4bd9-a0b5-15e034180873`) to that branch.
- Copied the session's two configured delivery areas, `Boys Hostel` and `Girls Hostel`, into the new branch's `branch_delivery_areas` records with their existing zero delivery charges.
- Preserved the original session-scoped `delivery_areas` rows. Customer checkout and delivery pricing remain sourced from those original session rows.
- Verified the new branch is active/default, the session references its branch ID, both branch area records exist with zero charge, and the session currently has zero orders.
- No rider, rider assignment, order, dispatch function, policy, grant, or frontend file was changed by this mapping operation.

This resolves the previously open branchless-session data decision for Midnight Cafe. It does not by itself complete branch-scoped rider dispatch. The rider security work remains a coordinated database + frontend change and must pass isolated regression tests before production rollout.

### Owner workflow and design constraints

The owner has explicitly instructed that this work must preserve every existing workflow and the current design. No visual redesign or customer-portal styling/layout changes are permitted. Any rider-area management must use a straightforward configured-area selection, not free-text entry, while preserving the existing rider login, session resume, profile contact edits, shift controls, delivery acceptance, and customer-PIN completion flows. Customer checkout delivery areas and charges must remain unchanged.

Implementation is being prepared on the isolated Git branch `work/branch-scoped-rider-security`; no production application or rider-security database changes have been made.


### Branch delivery-area source verification (27 December 2026)

A read-only production check confirms there are currently no sessions with a null `branch_id`. It also exposed an important source-of-truth distinction that the implementation must preserve:

- Customer checkout and delivery pricing are configured in session-scoped `delivery_areas` rows (`session_id`, `name`, `charge` / `delivery_charge`).
- The separate `branch_delivery_areas` table is not consistently populated: Burger Blaster's `bahria town` branch currently has zero rows there, while its six sessions each have the same two configured session areas (`Khuda Baksh colony`, `Sadar cantt`). The Burger Blaster branch named `Burger Blaster` has two branch-area rows and eight sessions with those same two session areas. Midnight Cafe Main Branch has two branch-area rows and one session with `Boys Hostel` and `Girls Hostel`.
- Therefore, staff area choices and assignment validation must derive the allowed area names from the staff session's branch and the active/configured sessions' existing `delivery_areas` rows, deduplicated by normalized area name. Do not treat `branch_delivery_areas` as a complete source and do not write into it as part of rider assignment.
- Keep each customer's existing session-level delivery area list and charges untouched. The rider assignment should store the selected branch identity alongside the normalized area name; dispatch must match both against the order's session branch.

Current live rider data remains empty (zero rider assignments; no rider records were found in the prior inventory check), so there is no existing assignment backfill to perform. This is still not permission to change production functions or schema before the coordinated migration and regression suite are validated.


### Multi-branch isolation architecture audit (27 December 2026)

The next rollout must address more than rider assignments. A read-only review of the live schema and RPCs found that the current branch support is only partial:

**What already exists**
- `sessions.branch_id` links a staff shift/QR session to a restaurant branch.
- A unique partial index, `sessions_one_active_branch_idx`, already permits at most one active session per restaurant + branch. This is the right concurrency boundary for separate branch counters.
- `staff_list_branches` and `staff_set_current_branch` exist. Branch switching is currently blocked when that session has active orders.
- Customer QR menu lookup resolves the exact QR secret to a session and then returns `menu_items` for that session. Customer active promo also reads the exact session's promo fields. This prevents a QR from directly querying another session's menu/promo.
- RLS on `menu_items`, `deals`, and `delivery_areas` currently scopes staff access to the owning `session_id`.

**Confirmed gaps that block a real multi-branch launch**
1. The live `_staff_login_unratelimited` still searches for an active session by `restaurant_id` only, so it can resume/lock the restaurant's latest active shift instead of selecting a specific branch. Its new-shift path also copies from the latest restaurant session, not the latest session for the selected branch. This defeats the existing per-branch active-session index and prevents two branches from operating independently at the same time.
2. `menu_items`, `deals`, and `delivery_areas` are session-owned, not branch-owned. The new-shift routine clones these rows from the previous session. This makes them shift snapshots and can propagate one branch's current data into another branch's new shift if the previous session belongs to a different branch.
3. Live Burger Blaster currently has two branches and 14 sessions. Each of those sessions presently has 38 menu rows, 3 deals, and 2 delivery areas. The counts are consistent across both branches, but counts alone do not prove every row is identical. The current session-clone behavior is the likely reason branch data has been copied across sessions; row-level content comparison is still required before any migration or cleanup.
4. Customer QR menu/promo lookup is session-specific, which is a useful isolation boundary, but the QR must be tied to the intended branch's session. The app must not let a branch's QR/session accidentally resolve to another branch's active session.
5. Delivery areas must be maintained independently per branch. Customer checkout must continue reading the selected branch session's existing `delivery_areas` rows and charges. Rider matching must additionally validate that the order's session branch and rider assignment branch are identical.

**Implementation direction**
- Keep one restaurant account with multiple independent branches.
- Allow one active counter session per branch at the same time. Staff must select a branch before login/resume; branch selection must be part of the server-validated login/session path, not just a client-side filter.
- Preserve session-specific QR secrets and orders, but make branch-owned menu, deals, delivery-area configuration and promo settings the source of truth. Each shift/session should read the selected branch's configuration, rather than cloning another branch's session data.
- Keep branch-scoped RLS/RPC checks on every staff write and customer read. Verify branch ownership through the authenticated session on the server.
- Do not merge or delete current menu/deal/area rows until row-level comparisons, ownership mapping, and rollback-safe migration tests are complete.
- No production function, policy, schema, menu, deal, delivery-area, or order data was changed during this audit.

**Required multi-branch regression tests**
- Two branches of one restaurant can be active simultaneously, with separate staff sessions and QR secrets.
- A login/resume for Branch A never resumes or locks Branch B's session.
- New shift for Branch A copies only Branch A's branch-owned settings; Branch B's settings are never used as a fallback.
- Branch A menu, item prices, availability, deals and promo changes do not appear in Branch B customer QR or counter views, and vice versa.
- Branch A delivery-area names and charges are visible only to Branch A QR checkout; Branch B can independently configure its own list and charges.
- An order created from Branch B QR is always attached to Branch B's session and cannot enter Branch A's counter/kitchen/rider queue.
- Staff branch switch cannot silently move an active session or its historical orders to another branch.
- Existing single-branch restaurants and all tested order/payment/kitchen/rider workflows remain functional.

This audit changes the implementation priority: branch-aware login/session concurrency and branch-owned configuration are foundational. Rider branch assignment remains a dependent workstream and must be implemented after these boundaries are defined.


### Cross-branch configuration fingerprint check (27 December 2026)

A read-only content fingerprint comparison was run for all 14 Burger Blaster sessions. The six sessions linked to `bahria town` and the eight sessions linked to `Burger Blaster` each currently have one identical menu fingerprint, one identical deals fingerprint, and one identical delivery-area fingerprint across every session. This confirms that the two branches currently carry identical menu/deal/area content. It does not by itself prove unauthorized customer visibility, because each QR menu lookup is session-bound; it does show that the intended branch-specific configurations have not yet been established in the stored data.

The branch settings UI also calls `staff_set_current_branch` and displays a success message, but the handler does not refresh its in-memory session object after the server changes `sessions.branch_id`. This can leave the visible dashboard context stale. Branch switching should be corrected as part of the new branch-selection/session flow, not patched in isolation.


### Login path and implementation boundary confirmed (27 December 2026)

The frontend path was checked in `src/pages/CounterDashboard.jsx`:

- The visible staff login calls `staff_login` with restaurant name, PIN, activation code, tab secret, silent flag and device token. There is currently no branch ID in this request.
- Silent resume calls `staff_resume` with only the tab secret. Therefore, branch selection cannot be reliably bolted onto the current post-login Settings branch switch.
- Login creates a fresh anonymous Auth identity before calling the RPC. The existing same-tab resume depends on the stored tab secret and anonymous identity; this behavior must be preserved.
- After login, the Counter Dashboard seeds the starter menu only for a first-ever restaurant. Existing shifts are populated server-side. The new branch-aware login must not trigger starter-menu seeding for an existing branch.
- The existing heartbeat is keyed by session ID and must remain so. A transient heartbeat/network error must not log staff out.

The current branch switch in Settings is post-login and only displays a success message after updating `sessions.branch_id`; it does not refresh the parent CounterDashboard session state. This confirms that a pre-login branch selector and branch-aware resume contract are required, while a local Settings-only patch would not solve independent branch sessions.

A PostgreSQL 16 branch-foundation contract test and a dedicated CI job have now been added on the isolated work branch. This fixture checks the intended database invariants (one active session per branch, concurrent sessions across two branches, rejection of cross-restaurant branch links, and separate menu/deal/area rows). It is explicitly not represented as an integration test of the production RPCs. The actual login, clone, RLS, QR, Realtime and rider dispatch tests remain required before production changes.


### Staff multi-branch authentication follow-up (27 December 2026)

The live function review confirmed the following precise behavior:

- `staff_login` is the rate-limited wrapper. It hashes restaurant + authenticated UID and restaurant + client IP into separate failure buckets, applies the configured 5-per-user and 30-per-IP limits, and records only invalid-PIN failures.
- `_staff_login_unratelimited` validates restaurant/PIN and device recovery, but its active-session and previous-shift queries are restaurant-wide. New shifts clone configuration from the latest session for the restaurant, without branch filtering. This is the confirmed implementation gap behind simultaneous independent branch operation.
- `staff_resume(p_tab_secret)` looks up the exact access row by `auth.uid()` + tab secret and then resumes that access row's session. It does not select a session by restaurant. The returned session already contains its branch. A branch parameter is not needed for resume; the server must instead reject resume if the session or its assigned branch is inactive.
- The login UI currently collects restaurant name, PIN and optional activation/recovery code. CounterDashboard creates a fresh anonymous Auth identity for interactive login, and uses the existing identity + tab secret for silent resume. Preserve these behaviors.
- `staff_access` has a unique constraint on session_id, while user_id is indexed but not unique. This permits one user to hold distinct sessions in separate tabs/devices, subject to the active-session rules.
- `sessions.branch_id` has only a single-column FK to restaurant_branches.id. That does not enforce same-restaurant ownership. A composite FK or equivalent server-side ownership guard is required before branch IDs are trusted.
- The active-session unique index already scopes by restaurant_id + branch_id. It should remain the final concurrency guard.

The pre-login branch picker must not expose branch names through an unauthenticated restaurant-name lookup. Require valid PIN and applicable new-device recovery before returning branch options, preserve the existing rate limits, and revalidate the chosen branch and credentials in the final login transaction. Do not weaken auth or add an unmetered PIN-check endpoint.

This is a read-only review. No production DDL, function, grant, RLS, Auth, frontend, or deployment change was made.


## CI verification update (27 December 2026)
- Latest multi-branch PR head reviewed: `a349fbcf3a02c87ac0e440cf4f533ee6d06a649f`.
- GitHub Actions run 52152170227 completed with all jobs successful: branch foundation contract, payment SQL regression, and release checks.
- This confirms the test fixtures and existing regression checks pass. It does not close the live two-tenant isolation drill or validate production RPC/RLS behavior.
- Cloudflare Pages preview for the branch was successful. No production deployment or production database mutation was performed.


## Rider branch-isolation contract extension (28 December 2026)

A separate PostgreSQL 16 fixture, `tests/sql/rider_branch_isolation_contract.test.sql`, has been added to the work branch and wired into its own CI job. The fixture now checks:

- Staff can assign a rider only when rider and staff session belong to the same active branch.
- The requested delivery area must be configured for that exact staff session/branch.
- Composite ownership prevents a rider-area assignment from claiming a different restaurant/branch tuple.
- Cross-restaurant branch IDs cannot be attached to a rider.
- Dispatch selects only active, on-duty riders assigned to the order's exact branch and area.
- Dispatch does not fall back to a restaurant-wide or unassigned rider.
- Rider self-profile area input cannot alter the staff-approved primary routing area.

**Important test boundary:** this is a PostgreSQL contract fixture with isolated stand-in tables and functions. It validates the intended invariants and test harness, not the deployed Supabase RPC bodies, RLS policies, Auth identity, or Realtime behavior. The production rider functions remain unchanged. Do not treat this as proof that live rider routing is already branch-isolated.

The current production login functions were re-read in a read-only query on 28 December. The existing rate-limited `staff_login` wrapper calls `_staff_login_unratelimited`; the latter still selects active and previous sessions restaurant-wide and creates a new session without explicitly persisting the selected branch. Its snapshot-copy exception blocks still suppress some errors. `staff_resume` still resumes the exact tab-secret session without checking whether its linked branch remains active. These are still implementation blockers.

No production schema, function, policy, rider assignment, session, frontend, or Cloudflare deployment was changed in this batch.


## Isolated staging readiness re-check (28 December 2026)

A fresh read-only catalog comparison was run against production project `vawynibsdxjppcaibdvo` and isolated staging project `tycwwuzagdrfuidhbrqg`.

- Production currently has 49 public base tables, 207 public functions, and 50 public RLS policies.
- Staging currently has only 3 public tables (`admin_audit_log`, `restaurant_plans`, and `staging_admin_key`), 2 public functions, and 0 public RLS policies.
- Production reports 40 applied migrations in its migration history; staging reports only 4 staging-specific harness/recovery migrations. The repository migration folder is not a faithful reconstruction of the live production migration history.
- Production has application-specific tables including sessions, staff_access, restaurant_branches, branch_delivery_areas, riders, rider_area_assignments, orders, menu_items, payments, and customer/rider access records. These are not present in staging.
- Production extension inventory includes pgcrypto, pg_trgm, pg_stat_statements, supabase_vault, uuid-ossp, and plpgsql. This inventory must be reconciled before attempting a faithful schema rebuild.

### Decision

Staging is **not currently a valid integration-test environment** for branch-aware login or rider isolation. The PostgreSQL contract fixtures in GitHub remain useful for testing modeled constraints, but they do not execute the live RPCs, RLS policies, Auth identity lifecycle, or Storage/Realtime boundaries.

Do not apply the old `schema.sql`, copy production data, or run branch migrations against production as a workaround. The next safe engineering task is to reconstruct a versioned, reviewed schema baseline from the live catalog and repository history, then add synthetic-only fixtures and validate the resulting staging project. This requires careful treatment of Auth/Storage schemas and privileged functions; a blind dump-and-replay is not an acceptable shortcut.

No production or staging schema/data/function was changed during this re-check. No Cloudflare deployment was triggered.


### Schema reconstruction inventory (28 December 2026)

The production catalog was also checked for non-table objects and Storage configuration:

- Public schema has 132 indexes, 15 triggers, 50 RLS policies, 199 SECURITY DEFINER functions, and 8 non-SECURITY-DEFINER functions.
- The public schema has no views, enums, or standalone sequences in the current catalog snapshot.
- Four Storage buckets exist: `menu-photos`, `payment-qr`, `restaurant-logos`, and `rider-photos`. All are public, each currently has a 10 MiB upload limit and image MIME allow-list. Their bucket and object policies must be reconstructed separately from ordinary public-schema DDL.
- Branch-related production structure is incomplete for the desired feature: `sessions.branch_id` exists, but `riders` has no `branch_id`; `rider_area_assignments` has no `branch_id`; `branch_delivery_areas` has both branch and restaurant IDs. Existing ownership checks and FKs need a deliberate migration plan, not a blind column addition.

This inventory is a snapshot, not a schema dump. It narrows the work required to rebuild staging: tables/constraints/indexes/triggers/functions/grants/RLS, Auth-dependent behavior, Storage bucket policies, and synthetic fixture identities must all be covered. No database object or Storage configuration was changed.


## Verification update (28 December 2026, 07:39 PKT)

- GitHub Actions run `52210411706` for PR head `98d9f2e4171779fd8874d0be807db19c065faf96` completed successfully. The workflow conclusion is success. This is CI evidence for the configured release checks and contract fixtures, not a live Supabase integration pass.
- Cloudflare Pages reported a successful branch-preview deployment for this same commit at `https://work-branch-scoped-rider-sec.get-order.pages.dev`. This is a preview deployment only; the canonical production site was not changed by this batch.
- The staging project remains incomplete. Its current Supabase advisor reports 3 RLS-enabled tables without policies, 1 table without a primary key, and 1 authenticated-callable SECURITY DEFINER warning on the staging-only recovery-reset RPC. These are staging findings and must not be conflated with production.
- Production advisor still reports 134 authenticated-callable SECURITY DEFINER warnings and leaked-password protection disabled. The 134 count is an exposure inventory, not a vulnerability count. No blanket revoke or Auth setting change was made.
- No production/staging schema, data, RLS, grants, functions, Auth settings, frontend, or Cloudflare production deployment was changed in this verification pass.


## Staging reconstruction progress (28 December 2026)

The first controlled schema-only rebuild has now been applied to the isolated staging project `tycwwuzagdrfuidhbrqg`. Existing staging rows and the staging-only recovery helper have been preserved.

Applied staging migrations:
1. `staging_public_schema_baseline_20261228`
2. `staging_public_acl_baseline_20261228`
3. `staging_storage_baseline_20261228`
4. `staging_realtime_publication_20261228`
5. `staging_shared_table_alignment_20261228`

Read-only parity verification:
- 49 production public tables and 539 columns match staging by table/column name, type, nullability, default, identity and generated-column metadata.
- 134 constraints, 132 indexes, 50 RLS policies, 15 triggers match.
- 205 production public function definitions match byte-for-byte after excluding the two staging-specific recovery harness functions.
- ACL privileges match for all 49 production tables and all 205 imported production functions.
- Four Storage buckets and all 16 Storage policies match. No production Storage objects or files were copied.
- Eight application tables in `supabase_realtime` match production. The separate `realtime.messages` managed publication was not recreated manually.
- Existing staging records remain: 2 `restaurant_plans`, 3 `admin_audit_log`, and 1 `staging_admin_key` row. The four Storage buckets contain zero copied objects.

### Remaining Auth configuration gate

The production Supabase advisor reports anonymous sign-ins enabled; the staging advisor does not report that setting. The connected Supabase tools can inspect projects and database objects but do not expose the hosted Auth Providers toggle. Before real staff/customer/rider integration tests, enable **Allow anonymous sign-ins** in staging only:
`https://supabase.com/dashboard/project/tycwwuzagdrfuidhbrqg/auth/providers`

Do not change the production Auth setting. This staging project must remain isolated, with synthetic users and fixture data only.

### Advisor interpretation

Staging reports the same 3 public-callable and 134 authenticated-callable SECURITY DEFINER warnings as production. These are inherited ACL/exposure inventory warnings, not proof of vulnerabilities. The 12 RLS-enabled/no-policy tables are the same 11 production tables plus the intentionally preserved staging-only `staging_admin_key`. The extra no-primary-key advisor finding is also confined to that staging-only table. Unused-index counts are higher in empty staging and are not a production regression.

### Release boundary

No production Supabase schema, data, function, RLS policy, grant, Auth setting, or Cloudflare application source was changed by the staging restore. The only Cloudflare production builds triggered during this work came from temporary staging documentation/SQL files briefly committed to `main`; those four files were moved to the work branch and removed from `main`. They do not contain application code or production SQL execution. The final queued Cloudflare builds must still be checked for completion.


## Rider photo Storage RLS finding (28 December 2026)

- **Finding:** `rider-photos` upload/update/delete policies directly queried `public.rider_portal_sessions`, but that table has an intentional authenticated deny-all RLS policy.
- **Observed effect:** real rider anonymous Auth identity successfully logged into the rider portal and received a valid portal session, but uploading to its own `rider-photos/{rider_id}/...` path returned Storage 403 `new row violates row-level security policy`.
- **Scope:** read-only audit confirmed the same policy shape on production. No production data, RLS, Storage policy or function was changed.
- **Fix:** a narrow `SECURITY DEFINER` predicate checks `auth.uid()`, the rider ID folder, non-revoked portal session and 30-day last-seen window. Storage insert/update/delete policies call this function rather than querying the RLS-deny-all table directly.
- **Staging:** fix installed in the isolated staging project. Live regression must prove rider-owned upload/read/update/delete succeeds and restaurant staff/other riders cannot upload or delete the file.
- **Production gate:** migration `supabase/migrations/20261228150000_fix_rider_photo_storage_rls.sql` is in the review branch only. Production remains unchanged pending explicit approval and full staging regression.


## Expanded live integration result and production gate (28 December 2026)

GitHub Actions run #238 passed all six jobs. The live staging job passed real anonymous Auth, branch-scoped login/resume, dine-in/takeaway customer order placement, RLS isolation, actual Realtime WebSocket branch fan-out, logo Storage ACLs, rider-photo Storage ACLs, rider portal lifecycle, fail-closed dispatch and persistent PIN lockout. Test fixtures, Auth identities and Storage objects were removed; final staging counts were zero.

The rider-photo policy defect was found in both staging and production by read-only comparison. Staging was fixed and live tested using a narrowly scoped SECURITY DEFINER predicate while keeping `rider_portal_sessions` RLS deny-all. Production remains unchanged. The production migration is present in the review branch only.

The CI dependency installation currently reports 9 npm audit vulnerabilities (2 moderate, 5 high, 2 critical). A non-blocking inventory step is being added to release CI so package/advisory details are visible. Do not run `npm audit fix --force`; any dependency upgrade must be reviewed and regression-tested.

Production release ordering remains: PR #45 hotfix first, then PR #42 branch-aware login, then rider-photo Storage policy migration, then Cloudflare Pages deployment. None of these production changes have been applied by this verification work.
