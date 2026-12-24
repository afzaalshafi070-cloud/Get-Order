# Get Order — Production Security & Tenant Isolation Audit

**Audit date:** 2026-12-25  
**Target:** Supabase project `vawynibsdxjppcaibdvo`  
**Method:** Read-only production catalog, grants, RLS policy, function metadata/definition and Supabase advisor inspection. No production data or schema was changed.

## Executive result

**No confirmed cross-restaurant data exposure was established by this read-only pass.** The critical customer/staff/rider row policies inspected use session membership checks tied to `auth.uid()`. However, this is a focused audit, not a penetration test, and it does not prove every RPC or every tenant boundary is safe.

## Verified controls

- All 49 ordinary/partitioned tables in the `public` schema have RLS enabled.
- No public-schema table was found with RLS disabled.
- Sensitive tables including `activation_codes`, `admin_users`, `admin_audit_log`, `admin_login_attempts`, `app_settings`, `order_delivery_pins`, `private_system_secrets`, `rate_limit_counters`, `registration_rate_limits`, `restaurant_management`, and subscription/payment administration tables are not directly exposed through ordinary table policies or have explicit deny policies.
- `orders` SELECT policy scopes rows to staff for the matching session, the owning customer/table, or a rider assigned to the relevant delivery area. Staff updates require `is_staff_for_session(session_id)` in both USING and WITH CHECK.
- `menu_items` SELECT is scoped to matching staff or a customer access record for that session. Staff writes require matching staff session access.
- `order_payments` and `payment_events` are readable only when the authenticated user's staff restaurant scope includes the row's restaurant.
- Staff and rider helper predicates inspected bind access to `auth.uid()`, an active session, and (for staff) a recent heartbeat.
- All 194 public-schema SECURITY DEFINER functions have an explicit function-level `search_path`; none were found missing it.
- The two SECURITY DEFINER functions executable by the `anon` database role were inspected:
  - `get_subscription_price_info()` returns configured public subscription pricing.
  - `rider_public_brand(text)` returns a limited public branding payload (restaurant name, logo URL and theme) via an internal helper that is not itself executable by anon.
  These appear intentionally public based on their returned data, but should remain under review if their return payload changes.
- Storage write policies for restaurant logos and menu photos require staff membership for the restaurant/session folder. Payment QR write policies are scoped to the authenticated user's staff restaurant IDs. Rider photo writes require a matching active rider portal session.

## Findings and caveats

### 1. Supabase advisor warnings need context

The Supabase security advisor reports:
- 11 tables with RLS enabled but no policies. These tables are deny-by-default for API roles, which is consistent with their sensitive/internal purpose; this is not automatically a vulnerability.
- 2 anon-executable SECURITY DEFINER functions listed above. Their limited public return payloads appear intentional.
- Many authenticated-executable SECURITY DEFINER functions. This is expected for an RPC-based app only when each function validates the caller, restaurant/session scope, and any admin credential internally. The advisor warning alone does not establish that every function is safe. A complete function-by-function authorization review remains outstanding.
- Anonymous-access policy warnings also arise because Supabase anonymous sign-ins use the authenticated Postgres role. Policies inspected for customer/staff/rider access are based on explicit identity/session predicates, not merely the role name.

### 2. Leaked-password protection is disabled

The Supabase advisor reports leaked-password protection is disabled. This applies to password-based authentication. The product primarily uses anonymous customer/staff session flows, but this setting should be reviewed before any password-based account feature is enabled. It was not changed during this audit.

### 3. Public Storage buckets

The following buckets are public: `menu-photos`, `payment-qr`, `restaurant-logos`, and `rider-photos`. Their contents can be read by anyone who obtains a public object URL. Public reads may be intentional for menus, restaurant branding, customer payment instructions and rider display photos. Do not store private identity documents, confidential payment evidence or other sensitive files in these buckets. Rider photo visibility should be explicitly accepted by the product owner.

### 4. RLS is enabled but not forced

All 49 public tables have RLS enabled, but none has FORCE ROW LEVEL SECURITY. Table owners and privileged service roles can bypass RLS by design. Service-role keys and database credentials must never be shipped to the browser or shared with a buyer in public documentation. This is a standard operational boundary, not evidence of an exposed client path.

### 5. Tenant isolation is not fully certified

The inspected high-value policies show restaurant/session scoping, but a complete audit still needs:
- Review of all SECURITY DEFINER function bodies, especially admin, registration, payment, rider and branch RPCs.
- Adversarial tests using two independent restaurant identities against every relevant RPC and storage path.
- Verification that no client-controlled restaurant/session identifier can be substituted to cross tenant boundaries.
- Review of all views, triggers, edge functions and deployment secrets.

## Recommended next actions

1. Complete a function-by-function review of all SECURITY DEFINER RPCs, prioritizing admin and restaurant-management functions.
2. Run a two-tenant negative-access test matrix in a safe test tenant, not by altering production customer records.
3. Confirm public rider-photo visibility is intentional; if not, plan a signed/private bucket migration separately.
4. Review leaked-password protection before introducing password-based authentication.
5. Keep service-role/admin secrets out of frontend bundles and buyer-facing documents.
6. Do not bulk-revoke RPC grants or change RLS policies based only on advisor warnings. Such changes could break the app's anonymous-auth and RPC architecture.


### 6. Function-by-function authorization review: admin, registration, payment and rider (2026-12-25)

A focused source-level review was performed against live PostgreSQL function definitions and EXECUTE privileges:

- All reviewed callable `admin_*` SECURITY DEFINER functions either call the private `_admin_assert(p_admin_key)` guard or directly call `verify_admin_key(p_admin_key)`. The guard compares the supplied key to the protected `app_settings.admin_key` value and records failed attempts against authenticated-user and gateway-IP buckets. It is not executable directly by anon/authenticated callers.
- The legacy `admin_upsert_payment_account(...10 args)` overload is a thin wrapper around the guarded 13-argument overload and is not executable by anon or authenticated. Likewise, older admin helper overloads that are not granted EXECUTE are not externally callable.
- `admin_verify_key(text)` requires a non-null `auth.uid()`, applies UID/IP throttling, and returns a boolean-style result without exposing the stored key.
- `self_register_restaurant(...)` validates name, PIN and phone, rate-limits by normalized phone, device token and gateway IP, rejects duplicate restaurant IDs/phone numbers and applies a two-restaurants-per-device limit. It creates a hashed recovery code and returns the one-time plaintext recovery code at registration. This return is expected to be treated as a secret by the client and never logged or shared.
- `activate_restaurant(...)` consumes an unused activation code under row lock and creates a session, but its current function EXECUTE privilege is false for both anon and authenticated roles. It is therefore not exposed to normal API callers in the current grants snapshot; do not grant it without reviewing the intended current activation flow.
- Customer payment RPCs reviewed call the private customer/session/table assertion helper and load the requested order within that same session before operating on payment state. The payment lifecycle guard added earlier is present in the customer initiation path.
- Staff payment review calls `assert_staff_for_session(session_id, tab_secret)` before changing payment state.
- Rider portal mutations reviewed bind the portal token hash to `auth.uid()`, an unrevoked/non-expired rider portal session, and the assigned rider/order relationship. Rider completion PIN verification is scoped to that portal session and order.
- Delivery dispatch checks that the caller is an actor for an active session belonging to the supplied restaurant ID before invoking its private implementation. Rider assignment checks actor authorization for the order. Private implementation helpers are not granted to anon/authenticated callers.
- No dynamic SQL execution pattern was detected in the reviewed admin, registration, payment, dispatch or rider function definitions.

**Result:** no confirmed authorization bypass was found in this focused function set. This is a code/catalog review, not a two-tenant adversarial runtime test. It does not cover every one of the 194 SECURITY DEFINER functions, every view/trigger, or edge-function request path. In particular, a safe two-tenant negative-access matrix still requires an isolated test environment with two independent identities and seeded test records.



### 7. Remaining RPC, view, trigger and Edge Function review (2026-12-25)

A second read-only pass covered the remaining public-schema SECURITY DEFINER RPCs and database automation:

- The public schema currently has **zero ordinary views** in `information_schema.views`; therefore no public view was found bypassing RLS. This check does not cover materialized views or objects in non-public schemas.
- Supabase reports **zero deployed Edge Functions** in this project at the time of review.
- The database catalog reports **16 triggers** across alerts, orders, overheads, raw materials, restaurant management and sessions. The trigger definitions inspected cover rate limiting, order stock handling, delivery verification flags, protected order/session fields, loyalty crediting, updated timestamps and default branch selection.
- The order stock deduction helper is protected against direct invocation by requiring trigger depth; its implementation is not executable by anon/authenticated callers.
- The session identity-field protection trigger only permits protected PIN/QR/rider-secret changes when the transaction-local `table_order.allow_security_update` setting is enabled. The reviewed public PIN-change RPC sets this flag only after checking authenticated user, matching staff access, tab secret and current PIN.
- Customer-facing public data RPCs reviewed expose limited intended data: approved restaurant reviews, active promo text/image, active payment-account instructions, public subscription pricing and rider branding. The active payment-account function returns the payment-instruction fields (bank/account title/account number/IBAN/QR/instructions) and is callable by authenticated-role sessions; these are intentionally customer-visible payment destinations, not private merchant credentials.
- `staff_revoke_invite(uuid,text,text)` has no authorization check in its body, but current catalog grants show EXECUTE is false for both anon and authenticated, and repository search found no application call. It is not currently exposed through the normal Data API roles. It should remain ungranted or be repaired before reuse.
- `dispatch_delivery_order(uuid,integer)` is callable by authenticated-role sessions and checks `is_actor_for_order`. That helper accepts either the order's customer UID or an actor (staff/rider) for the session. This means a customer who owns an order can request the dispatch routine for that order. The routine only selects an available rider and attempts assignment; no cross-restaurant order identifier can pass the ownership predicate. Whether customers should be allowed to trigger dispatch is a product/workflow decision; confirm this before relying on the RPC as staff-only dispatch control.
- `customer_active_promo(uuid)` accepts a session UUID and returns only the promo text/image/timestamp for that session. This is customer-facing display data, but it is not independently bound to a QR secret or customer-table membership. Treat promo content as public and non-confidential.
- The remaining callable SECURITY DEFINER functions screened by the catalog use one or more of authenticated UID, staff/session assertion, customer/table assertion, QR secret, rider portal session, actor membership or admin guard patterns. This pattern scan is a triage aid, not proof that every function's full logic is correct.

**Result:** no confirmed cross-tenant data disclosure or direct privilege bypass was found in this second pass. The ungranted legacy invite helper and customer-triggerable dispatch path are documented follow-ups, not silently modified. No production schema, grants, data, or deployment settings were changed.


## Audit decision

**Focused controls review: PASS WITH FOLLOW-UP ITEMS.**  
**Full security certification / penetration test: NOT PERFORMED.**  
**Production changes made during this audit: NONE.**
