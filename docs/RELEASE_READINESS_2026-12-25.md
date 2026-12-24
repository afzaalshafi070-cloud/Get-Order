# Get Order — Release Readiness & Buyer Handover

**Review date:** 2026-12-25  
**Repository:** `afzaalshafi070-cloud/Table-Order`  
**Production platform:** Cloudflare Pages  
**Database platform:** Supabase

This document separates evidence-backed results from work that still requires verification. A checklist marked "passed" is based on a recorded automated check or a user-reported manual test. It is not a substitute for a fresh independent penetration test or a buyer's own acceptance test.

## 1. Product scope

Get Order is a multi-restaurant QR ordering system with:
- Customer menu, cart, order placement and order tracking
- Counter/staff dashboard
- Rider portal with duty and delivery workflow
- Restaurant branding and QR entry points
- Admin panel for platform operations
- Supabase-backed data, RPCs, RLS and realtime features

## 2. Evidence-backed checks

| Area | Recorded result | Evidence type |
|---|---|---|
| Rider duty ON/OFF | Passed | User-reported manual test |
| Rider accepts and completes delivery using customer PIN | Passed | User-reported manual test |
| Delivery completion timestamp | Fix applied and production function verified | Production SQL verification |
| Counter dashboard session recovery after background/refresh | Passed | User-reported manual test |
| Counter cannot mark delivery as served | Guard added to UI and server-side customer completion RPC | Code + production migration history |
| Customer cannot complete delivery without rider PIN | Server-side RPC guard applied | Production SQL verification |
| Payment lifecycle guards for cancelled and completed delivery orders | Passed | Isolated PostgreSQL regression suite + production migration verification |
| Payment rejection and successful verification display | Rejection state confirmed on live customer screen: `Payment: REJECTED`, rejection reason and `Retry Payment` appear; the old incorrect success message is absent. The reason text `yuu` was intentionally entered for testing. | User-reported live manual test + screenshot |
| Payment success state and refresh persistence | Still requires final live verification after the latest correction | User test pending |

## 3. Important production safety rules

- Do not change the locked customer portal layout or styling without explicit owner approval.
- Do not run destructive SQL or alter historical order/payment records as cleanup.
- Do not expose Supabase service-role keys, admin keys, staff PINs, rider tokens or customer secrets in frontend code, screenshots or buyer documentation.
- Do not use real customer orders for false payment claims. Use a dedicated demo tenant or a controlled low-value test transaction.
- Delivery orders must be completed through the rider workflow and customer PIN, not the Counter "Serve" action.
- Never deploy a database migration until its SQL has been reviewed and its rollback/impact understood.
- Keep all new work on free tiers unless the owner explicitly approves a cost.

## 4. Final release checklist

### A. Must verify before declaring sale-ready
- [x] Confirm latest main commit `d748308def314078a71a7fcf80c01f07d615d6e0`: GitHub Release Checks run #29 completed successfully.
- [x] Confirm Cloudflare Pages deployment `ee24e6d1` is successful and corresponds to main commit `e1215912160ff085bd000519589c6ee0f1a9cf54`.
- [x] Re-test payment rejection message after the latest correction: rejected status, intentionally entered reason and retry action are visible; no false success message appears.
- [ ] Re-test payment success state and ensure action buttons disappear only after successful verification.
- [ ] Verify customer payment status remains correct after refresh and reopening the order.
- [x] Complete focused production RLS and SECURITY DEFINER review, including prioritized admin/registration/payment/rider RPCs, remaining RPC triage, triggers, views and Edge Function inventory. See `docs/SECURITY_TENANT_AUDIT_2026-12-25.md`.
- [ ] Complete isolated two-tenant adversarial runtime tests. No free Supabase development branch currently exists; do not create a billable branch without owner approval.
- [ ] Complete frontend bundle and repository-history secret scan. Do not treat database catalog review as proof that no secret ever entered Git history.
- [ ] Review Supabase backup/restore options and document what is actually available on the current plan.
- [ ] Run a final browser/mobile smoke test for customer, counter, rider and admin routes.
- [ ] Record known limitations and supported browser/device expectations.

### B. Buyer handover package
- [x] Product overview and feature list
- [x] Architecture and deployment map
- [x] Environment variable names (never secret values)
- [x] Migration review and application safety instructions (live/repository migration reconciliation remains a buyer cutover task)
- [x] Cloudflare Pages deployment instructions
- [x] GitHub repository and branch/release process
- [x] Admin/staff/rider onboarding and credential rotation procedure
- [x] Backup, restore and incident recovery guidance (actual plan capabilities and restore drill remain unverified)
- [x] Third-party services, plan limits and potential recurring-cost disclosure
- [x] Ownership transfer checklist for GitHub, Cloudflare, Supabase and domain
- [x] Post-transfer smoke test and acceptance checklist

Full guide: `docs/BUYER_HANDOVER_2026-12-25.md`.
## 5. Known boundaries and claims not yet justified

The following must not be represented to a buyer as independently certified or guaranteed:
- Focused database authorization review is complete, but no isolated two-tenant adversarial test or independent third-party penetration test is recorded.
- No formal load/stress test or capacity guarantee is recorded.
- No formal disaster-recovery drill is recorded.
- No complete legal, privacy or jurisdictional compliance review is recorded.
- A successful test of the main workflows does not guarantee every browser, device, network or restaurant configuration.
- A target sale price is not a verified market valuation.

## 6. Release decision

**Current decision: NOT YET DECLARED SALE-READY.**

The core order, rider and payment paths have substantial recorded testing. The focused database security review is documented. GitHub Release Checks run #29 passed for commit `d748308...`; the later documentation-only commit `e121591...` has no associated workflow run. Cloudflare deployment `ee24e6d1` for `e121591...` is verified successful. The live rejection-state retest is now passed. Payment-success state/refresh persistence, isolated two-tenant adversarial testing, full Git-history secret scanning and buyer-specific migration/backup validation remain open. Do not yet claim independent security certification or final sale readiness.

## 7. Change control

Any final fixes should be narrow, tested and reviewed. Avoid feature additions, broad refactors and customer-portal visual changes during release closure. Record each production change with its commit, test result and deployment identifier.
