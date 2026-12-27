# Get Order: Backup, Restore and Tenant-Isolation Drill

Last reviewed: 27 December 2026

## Purpose and safety boundary

This is an execution checklist, not evidence that a backup or restore has already succeeded. Run it only against a separate test project or a verified isolated restore target. Do not experiment with destructive restore operations on the live Get Order project.

No paid Supabase plan, paid compute, new project, database branch or external backup service is assumed or authorized by this document. First confirm which backup/export features are available on the current plan. If a safe isolated target is not available at no cost, stop and record the drill as blocked rather than testing against production.

## 1. Before a drill

- Record the source project reference, current migration list, application commit and date/time.
- Confirm who owns the restore target and that it contains no data that must be preserved.
- Confirm the backup/export method and its coverage: database schema/data, Auth users, Storage objects, Edge Functions, secrets and project configuration are separate concerns and must not be assumed to travel together.
- Never copy service-role keys, database passwords, JWT secrets or other credentials into GitHub, this document, screenshots or chat.
- Confirm that the restore target is isolated from production email, payment, webhook and customer traffic.
- Record the expected result and rollback/stop condition before starting.

## 2. Backup/export evidence

Capture evidence without exposing credentials or customer personal data:

- Backup/export creation timestamp and source project reference.
- Backup/export type and whether it includes schema, table data, functions and policies.
- Separate evidence for Storage objects and Auth/configuration if those are in scope.
- File size and a checksum where a downloadable export is available.
- Any omitted objects, unsupported features or plan restrictions.

A successful export command alone does not prove restorability.

## 3. Restore drill

Only proceed on the isolated restore target:

1. Confirm the target project reference twice and verify it is not the production project.
2. Restore using the documented method for the backup format and current Supabase plan.
3. Apply or verify the expected migrations without modifying production.
4. Check that required tables, indexes, constraints, RLS policies, functions and triggers exist.
5. Verify representative records and relationships using non-sensitive test data.
6. Verify Storage separately by checking expected test objects and access behavior.
7. Verify Auth separately with a designated test account; do not export or expose user credentials.
8. Run the application against the isolated target only, using test credentials and non-production URLs.
9. Confirm tenant separation, customer ordering, counter operations and rider access using test tenants.
10. Record duration, errors, missing objects and any manual repair steps.

## 4. Two-tenant isolation acceptance

Use two synthetic test restaurants, Tenant A and Tenant B, with unrelated test menus, tables, orders and staff sessions. Do not use real customer records.

- Tenant A can read and update only its own restaurant-scoped records.
- Tenant B can read and update only its own restaurant-scoped records.
- A Tenant A session cannot retrieve Tenant B orders, payment claims, staff data, rider assignments or settings by changing a restaurant/table/order identifier.
- Public QR endpoints return only the intended restaurant's public menu and branding.
- Rider access is limited to the intended assignment/restaurant scope.
- Admin-only RPCs reject missing or invalid admin authorization.
- Realtime subscriptions do not deliver the other tenant's private events.
- Storage paths and policies do not allow one tenant to overwrite or enumerate another tenant's private assets.
- Repeat negative checks with both authenticated and anonymous client contexts where the feature supports them.

A pass requires evidence for both allowed access and denied cross-tenant access. UI hiding alone is not an authorization test.

## 5. Completion record

Mark the drill complete only when all applicable evidence is saved:

| Check | Status | Evidence / notes |
|---|---|---|
| Backup/export created | Not run | |
| Scope and omissions documented | Not run | |
| Restore completed in isolated target | Not run | |
| Schema and RLS verified | Not run | |
| Storage verified | Not run | |
| Auth verified | Not run | |
| Tenant A isolation passed | Not run | |
| Tenant B isolation passed | Not run | |
| Realtime isolation passed | Not run | |
| Application smoke tests passed | Not run | |
| Restore duration recorded | Not run | |

Do not advertise backup/restore as tested or certified until this checklist is completed with evidence. Do not represent the historical owner-reported tenant-isolation check as an independent penetration test.
