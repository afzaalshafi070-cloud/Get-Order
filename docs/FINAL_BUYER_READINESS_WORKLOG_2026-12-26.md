# Get Order — Final Buyer Readiness Work Log
Date: 26 December 2026
Repository: afzaalshafi070-cloud/Table-Order
Production demo: https://table-order-984.pages.dev

## Work completed in this pass

### 1. Live database inventory (read-only)
- Public schema functions: 205
- SECURITY DEFINER functions: 197
- Public schema RLS policies: 50
- Public schema ordinary views: 0
- Public schema triggers: 15
- Public tables with RLS enabled: 49
- Public tables with RLS disabled: 0

Counts are a point-in-time catalog inventory, not a security rating. The live count differs from earlier audit-document counts because the database has evolved; this report records the current snapshot.

### 2. Targeted callable-function review
The previously documented focused review remains consistent with the current permissions snapshot:
- get_subscription_price_info(): anon and authenticated can execute; PUBLIC cannot. Inspected output is public subscription pricing only.
- rider_public_brand(text): anon, authenticated and PUBLIC can execute. It returns restaurant branding fields for the rider experience. PUBLIC is broader than needed in principle; no production permission change was made. Before changing it, confirm the app call path and test the exact grant set in an isolated environment.
- Selected payment, staff and admin RPCs inspected earlier require session/customer/admin authorization and are not executable by anon/PUBLIC where those grants were checked.
- The sample review did not cover every one of the 197 SECURITY DEFINER functions. No global safety conclusion is claimed.



### 2A. Additional live policy, storage and repository checks (read-only)
- Public schema: 50 RLS policies. Storage schema: 16 policies.
- Of the public-schema policies, 12 target anon/authenticated roles and all 12 are explicit deny-all policies (USING false / WITH CHECK false). No unconditional true policy was found in the public or storage policy inventory.
- Storage has four public-read buckets: restaurant logos, menu photos, payment QR images and rider photos. This is consistent with the current product's public image display, but public URLs are not suitable for confidential documents or private payment evidence.
- A fresh catalog check returned zero public/storage base tables with RLS disabled.
- Supabase reports 132 authenticated-callable SECURITY DEFINER lint findings. These are callable through authenticated PostgREST role, not automatically exploitable; each function still needs authorization review. The inspected function ACL snapshot showed most helpers restricted to postgres/service_role, while selected application RPCs intentionally allow authenticated calls. rider_public_brand(text) remains the only identified function in this review with an explicit PUBLIC EXECUTE grant.
- Supabase project currently has zero Edge Functions deployed.
- GitHub default-branch code searches for common high-risk markers (SUPABASE_SERVICE_ROLE_KEY, BEGIN PRIVATE KEY, sk_live, AIza) returned no matches. Search for service_role found five SQL hardening scripts, which is expected documentation/code usage. This is only a default-branch code-search pass, not a full Git-history, release-artifact or deployed-bundle secret scan.
- No policy, grant, function, storage or application changes were made.

### 3. Existing security audit review
The repository's focused audit records:
- Sensitive tables deny direct API access or use explicit deny policies.
- Customer/staff/rider row policies inspected are scoped through authenticated UID, session membership, table/customer ownership or assigned rider relationships.
- Public storage buckets include menu photos, payment QR, restaurant logos and rider photos. Their object URLs are public by design; do not store private identity documents or confidential payment evidence there.
- Leaked-password protection is disabled. Do not enable it by upgrading a paid plan without owner approval.
- No confirmed cross-tenant disclosure or direct privilege bypass was established in the focused read-only review.
- Two-tenant adversarial runtime tests have not been completed. A focused source/catalog review is not a penetration test.

### 4. Remaining items that cannot honestly be marked complete
- Isolated two-tenant negative-access tests across critical RPCs and storage paths.
- Full per-function authorization review of all SECURITY DEFINER functions.
- Repository history and production bundle secret scan.
- Current-plan backup/restore capability confirmation and a restore drill.
- Fresh browser/mobile smoke test for customer, counter, rider and admin routes.
- Formal legal/IP ownership review and jurisdiction-specific sale agreement.
- Independent penetration test, load/stress test and compliance assessment.

These require either a safe isolated test environment, provider-specific verification, a qualified legal/security professional, or fresh device testing. No billable Supabase branch or paid test service was created.

## Safe production-change decision
No production SQL, RLS policy, function grant, storage policy, app UI, customer portal design or deployment was changed in this pass. This avoids breaking live customer workflows while the remaining test environment is unavailable.

## Buyer-facing verdict
Get Order is suitable for a controlled buyer demo and initial buyer due diligence with the limitations disclosed. It must not be described as penetration-tested, formally security-certified, load-certified or revenue-generating. The software is pre-revenue and has no verified paying customers or recurring revenue.

## Final next steps
1. Run isolated two-tenant tests and the targeted grant test for rider_public_brand().
2. Complete secret scanning and backup/restore verification.
3. Capture fresh demo screenshots/screen recordings and produce the final buyer deck.
4. Have a lawyer review and finalize the asset purchase agreement before accepting payment or transferring ownership.


### 5. Backup and restore verification (plan-level finding)
- Live Supabase organization plan was checked: Free plan. Project status is ACTIVE_HEALTHY; no development branches exist.
- Current Supabase documentation states that daily downloadable database backups are provided for Pro, Team and Enterprise plans, not Free. Free-tier projects are advised to export regularly with Supabase CLI db dump and keep off-site backups. Storage objects are not included in database backups and must be exported separately.
- Therefore an automated hosted backup/restore drill is not available to claim on this Free plan. No upgrade, paid branch, restore operation or destructive action was performed.
- Buyer handover must include a fresh logical database export, separate Storage object export, and a tested restore into a separate environment before taking over live operations. Keep all exports encrypted and outside GitHub.

### 6. Buyer presentation
- Created a separate 8-slide international buyer presentation covering product workflows, stack, verification snapshot, pre-revenue status, limitations and proposed USD 2,000 asking price.
- Presentation file is delivered separately in the ChatGPT conversation. It is a sales presentation, not proof of revenue, certification or independent security testing.
