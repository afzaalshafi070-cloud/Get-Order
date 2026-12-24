# Get Order — Buyer Handover Guide

**Prepared:** 2026-12-25  
**Repository:** `afzaalshafi070-cloud/Table-Order`  
**Production URL:** https://table-order-984.pages.dev  
**Hosting:** Cloudflare Pages  
**Database and authentication:** Supabase

This guide describes the current handover path. It deliberately contains no passwords, API keys, admin keys, staff PINs, rider tokens or customer data. Those must be rotated or transferred through the providers' secure ownership controls, never pasted into this document.

## 1. Product at a glance

Get Order is a multi-restaurant QR ordering application. Its recorded feature scope includes:

- Customer QR menu, cart, order placement and order status
- Counter/staff dashboard for incoming orders and service requests
- Rider portal with duty status, delivery assignment and customer-PIN completion
- Restaurant branding and QR entry points
- Platform administration
- Supabase-backed data, authorization policies, RPCs and realtime updates

The customer portal's current visual design is owner-locked. Any buyer-requested redesign should be treated as a separately approved change, not part of routine maintenance.

## 2. System map

| Component | Current location / role |
|---|---|
| Source code | GitHub repository listed above, default branch `main` |
| Frontend hosting | Cloudflare Pages project `table-order` |
| Production build | `npm run build`, output directory `dist` |
| Database | Supabase project currently associated with this deployment |
| Frontend configuration | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` |
| CI | GitHub Actions; inspect repository Actions for current workflow definitions |

The Supabase anon key is a public client key, not an administrative credential. Never put a service-role key or other privileged secret in a `VITE_*` variable or frontend bundle.

## 3. Deployment and change process

1. Obtain access to the GitHub repository and verify the default branch is `main`.
2. Review the repository's current README, package scripts, GitHub Actions workflows and Supabase migration directory before making changes.
3. In Cloudflare Pages, confirm the project is connected to the correct repository and production branch.
4. Confirm build command `npm run build`, output directory `dist`, and set the two frontend environment variable names listed above with values belonging to the buyer-controlled Supabase project.
5. Test changes in a non-production environment where available. Run the repository's CI checks and build before merging.
6. Merge only reviewed changes. Confirm the Cloudflare deployment references the intended commit and all deployment stages succeed.
7. Run a smoke test on the deployed version. Do not assume a successful build proves runtime correctness.

Do not copy production secrets into source control, issue comments, screenshots or handover notes.

## 4. Database and migration handling

- Review the actual migration files in the repository's Supabase migration directory and the live database migration history before applying anything.
- Apply migrations in their intended order using the documented Supabase workflow for the buyer-controlled project.
- Do not replay migrations blindly against an already populated production database.
- Do not run destructive cleanup or modify historical order/payment records as part of transfer.
- Re-check RLS policies, grants, SECURITY DEFINER functions, triggers and storage bucket policies after any database migration.
- The focused security review is documented in `docs/SECURITY_TENANT_AUDIT_2026-12-25.md`. It is not a third-party penetration test or certification.

The buyer should independently reconcile repository migrations with the live schema before accepting database ownership. This guide does not claim that the migration inventory has been independently reconciled.

## 5. Access, credentials and rotation

Before or during transfer, the current owner and buyer should agree on a secure cutover window.

- Transfer repository ownership or move the repository to a buyer-controlled GitHub organization. Do not share the seller's personal account password.
- Transfer the Cloudflare Pages project/account using Cloudflare's supported account/team ownership controls. Verify the custom domain and DNS after transfer.
- Transfer or recreate the Supabase project under buyer control. Verify database, Auth, Storage, Realtime, redirect URLs and project settings.
- Rotate all privileged credentials, admin secrets, database passwords, access tokens and any integration credentials. Do not send them in chat or commit them to Git.
- Reconfigure Cloudflare environment variables with buyer-controlled values. Redeploy and verify the application.
- Review staff PINs, rider access tokens and admin access. Revoke old sessions/tokens where supported and issue fresh credentials.
- Remove the seller's access only after the buyer confirms successful control and smoke testing.

Do not transfer personal email accounts, personal payment methods or unrelated cloud resources as a substitute for transferring project ownership.

## 6. Backup and recovery

Before transfer, the buyer must inspect the actual Supabase plan and available backup/export features. Availability, retention and point-in-time recovery depend on the active plan and provider terms.

Minimum prudent cutover:
1. Take an available database backup/export and securely store it outside the application repository.
2. Record the backup timestamp, project reference and export method.
3. Confirm how Storage objects are exported or transferred; a database dump alone may not include uploaded images/files.
4. Keep the original project intact until the buyer validates the new environment.
5. Perform a restore rehearsal in a separate non-production project if the plan and resources permit.

No successful disaster-recovery drill is currently claimed. Do not promise a recovery time or recovery point objective until tested.

## 7. Costs and third-party dependencies

The current deployment has been operated using Cloudflare Pages and Supabase. The owner has preferred free-tier options. Free-tier availability, quotas, limits and provider terms can change; the buyer must review the live account plan and usage before accepting the system.

Potential future costs include custom domain renewal, provider upgrades, database/storage/egress usage, email/SMS providers, monitoring and independent security testing. Do not assume these are included or permanently free. No paid service should be enabled without buyer approval.

## 8. Acceptance smoke test

After transfer and redeployment, use a dedicated test restaurant and test accounts. Do not generate false payment claims or test against real customer orders.

- Open a customer QR route and load the menu.
- Place a controlled test order and confirm it appears in Counter.
- Confirm a staff service request appears and can be cleared.
- Test payment pending, rejection and success states using a safe test method; verify state after refresh and reopening the order.
- Confirm delivery acceptance and completion through the Rider portal and customer PIN.
- Confirm Counter cannot complete a delivery order using the normal served action.
- Confirm staff session recovery after backgrounding and refreshing.
- Verify tenant separation using two separately controlled test restaurants/accounts.
- Verify admin access and rotate any initial credentials.
- Check mobile layout and the buyer's supported browsers/devices.

Record tester, date, build/commit, result and any defects. A buyer should not accept the system solely on the basis of the seller's historical manual tests.

## 9. Current verification boundaries

Recorded user tests cover rider duty ON/OFF, rider delivery completion using customer PIN, Counter session recovery, service requests, and payment rejection/success display. Automated SQL regression tests and a focused production database authorization review are also recorded in the repository documentation.

Still not claimed as complete:
- Independent third-party penetration test
- Full isolated two-tenant adversarial runtime test
- Full Git-history secret scan
- Formal load/stress or capacity testing
- Disaster-recovery restore drill
- Legal/privacy/compliance review across jurisdictions
- Universal browser/device compatibility

The buyer should treat these as known verification boundaries, not hidden guarantees.

## 10. Handover sign-off

Do not consider transfer complete until both parties confirm:

- [ ] GitHub repository ownership/access confirmed
- [ ] Cloudflare project, domain and DNS control confirmed
- [ ] Supabase project and database access confirmed
- [ ] Privileged credentials rotated and old access reviewed
- [ ] Environment variables reconfigured without exposing secrets
- [ ] Database and Storage backup/export documented
- [ ] Production deployment tied to the intended commit
- [ ] Acceptance smoke test completed and results recorded
- [ ] Known limitations and provider costs disclosed
- [ ] Seller access removed only after buyer acceptance

**Important:** This document is an operational handover guide, not a warranty, legal agreement, security certification or independent valuation.
