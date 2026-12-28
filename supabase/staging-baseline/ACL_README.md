# Production ACL snapshot for staging

Generated from production ACL catalogs on 28 December 2026.

- Public tables with captured ACLs: 49
- Table grant entries: 743
- Production functions with ACLs captured: 205 (two staging helper overrides excluded)
- Function grant entries: 354
- Public identity sequences with ACLs: 1

Apply only after the matching staging schema baseline has been installed and verified. This file must not be executed against production. The staging-only `staging_admin_key` table and the two recovery test helper functions are not modified.
