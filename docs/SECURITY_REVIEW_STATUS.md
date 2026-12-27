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
