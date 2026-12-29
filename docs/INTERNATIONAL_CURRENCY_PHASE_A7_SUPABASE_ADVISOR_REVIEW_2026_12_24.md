# Phase A7: Supabase Security and Performance Advisor Review

Date: 2026-12-24
Project: Get Order production Supabase project
Scope: Supabase advisor read-only inspection. No database changes made.

## Security advisor summary

The live security advisor reported these categories:

- 11 tables with RLS enabled but no policies.
- 2 SECURITY DEFINER functions executable by anon.
- 129 SECURITY DEFINER functions executable by authenticated.
- Additional anonymous-access policy findings for `riders`, `sessions`, `staff_access`, and `storage.objects`.
- Leaked-password protection disabled in Auth.

### Interpretation and safe handling

These are advisor findings, not proof that all listed objects are exploitable. Several tables intentionally use no client policies because they are only accessed by trusted SECURITY DEFINER RPCs or service-role code. Some functions intentionally accept authenticated callers but validate an admin PIN/key or tenant session internally.

Do not mass-revoke grants, switch functions to SECURITY INVOKER, add permissive RLS policies, or change anonymous sign-in behavior as a bulk fix. Those actions can break restaurant staff, QR customers, rider flows, or admin workflows.

Priority review:
1. Inspect the two anon-callable SECURITY DEFINER functions individually: `get_subscription_price_info()` and `rider_public_brand(text)`. Confirm the exact data returned is intended to be public and contains no secrets or private tenant data.
2. Review authenticated-callable SECURITY DEFINER functions by privilege and data exposure, starting with functions that accept admin keys/PINs and tenant/session identifiers.
3. Review the 11 RLS-enabled/no-policy tables against actual access paths. Preserve deny-by-default behavior where intentional.
4. Review anonymous policy findings in the context of the product's anonymous customer and QR-session architecture. Do not disable anonymous sign-ins as a shortcut.
5. Enable leaked-password protection only after checking current auth provider and user-impact implications; this is not required for the currency schema work.

## Performance advisor summary

The live performance advisor reported:
- 15 foreign keys without a covering index.
- 37 indexes currently reported as unused.

### Interpretation and safe handling

Unused-index findings are workload-window observations and are not sufficient evidence to drop indexes. Some indexes may be important for infrequent admin, delivery, reporting, or incident workflows. No indexes were dropped.

Unindexed foreign keys are candidates for review, not an automatic instruction to add 15 indexes. For each candidate, inspect table size, query plans, write frequency, and existing overlapping indexes before adding an index. In particular, avoid adding duplicate indexes to already-indexed order/session lookup paths.

## Currency migration relevance

No advisor finding authorizes or requires changing currency schema. Keep the currency migration separate from the general security/performance remediation work. The international-readiness branch remains isolated from production.

## Release gate

- Production DDL: none.
- Data writes: none.
- Function grants or definitions changed: none.
- RLS policies changed: none.
- Indexes created/dropped: none.
- Customer Portal design changed: none.
- Merge/deployment: none.

A targeted function-by-function security review and query-plan review remain separate work items. This report records the current baseline so future changes can be prioritized without bulk changes that risk breaking live restaurant workflows.
