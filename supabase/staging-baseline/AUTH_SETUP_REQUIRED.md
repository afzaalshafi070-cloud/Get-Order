# Staging Auth setup gate

The production application uses Supabase anonymous sign-ins for staff, customer and rider identities. The isolated Get Order Staging project (tycwwuzagdrfuidhbrqg) now has Allow anonymous sign-ins enabled and verified by real Auth API requests.

## Verified status

On 28 December 2026, actual POST /auth/v1/signup requests to the staging project issued anonymous sessions. GitHub Actions run #52241016985 then passed the live multi-branch integration smoke test using independent staff A/B, customer A/B, rider and PIN-rate-limit identities. Customer A/B menu, deals and orders reads were also verified as branch-isolated after real QR bootstrap.

Do not change the production project's Auth settings. No email/password provider, SMTP credentials, social provider, or production Auth user was copied for this work.

## Re-running the live staging smoke safely

The live Auth job does not run on every normal push. It is triggered by:
- GitHub Actions manual dispatch with run_staging_auth_smoke=true; or
- a push commit message containing [run-staging-auth].

Before triggering it, apply tests/integration/staging_multibranch_fixture_cleanup.sql and then tests/integration/staging_multibranch_fixture_setup.sql to the isolated staging project only. After the run, execute the cleanup SQL again and verify the test restaurant, branches, sessions, orders, riders, Auth users and rate-limit counters are all zero.

Never run the fixture on production. The browser-facing publishable key is used for the test; do not copy service-role or admin secrets into GitHub or logs.
