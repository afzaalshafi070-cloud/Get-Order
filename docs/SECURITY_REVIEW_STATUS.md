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
