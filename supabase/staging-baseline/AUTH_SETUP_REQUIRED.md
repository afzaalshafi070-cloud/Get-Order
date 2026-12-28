# Staging Auth setup gate

The production application relies on Supabase anonymous sign-ins for staff/customer/rider session identities. Staging must allow anonymous sign-ins for the authenticated integration smoke test.

## Required one-time staging-only action

Open the **Get Order Staging** project's Auth Providers page:

https://supabase.com/dashboard/project/tycwwuzagdrfuidhbrqg/auth/providers

Enable **Allow anonymous sign-ins**. Do not change the production project's Auth settings.

This toggle cannot be changed through the Supabase database migration tools connected in this session. The actual Supabase Auth endpoint is the source of truth for verifying whether the setting took effect.

No email/password provider, SMTP credentials, social provider, or production Auth user should be copied for this work.

## Verification history

On 28 December 2026, the staging Auth endpoint previously returned HTTP 422 `anonymous_provider_disabled`. The user has now confirmed the staging-only toggle was enabled/saved. A fresh real Auth/API smoke test is being run; do not treat the setting as verified until the endpoint and multi-branch RPC tests pass.

Do not enable or change anything in production. The disposable fixture contains synthetic staging-only records and must be removed after the run.
