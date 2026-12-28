# Staging Auth setup gate

The production application relies on Supabase anonymous sign-ins for staff/customer/rider session identities. The staging Supabase advisor indicates anonymous sign-ins are not currently enabled there, while production has the corresponding advisor warning showing that they are enabled.

## Required one-time staging-only action

Open the **Get Order Staging** project's Auth Providers page:

https://supabase.com/dashboard/project/tycwwuzagdrfuidhbrqg/auth/providers

Enable **Allow anonymous sign-ins**. Do not change the production project's Auth settings.

This toggle cannot be changed through the Supabase database migration tools connected in this session. After enabling it, the staging Auth API can be verified with a fresh anonymous sign-in, then integration tests can use synthetic identities.

No email/password provider, SMTP credentials, social provider, or production Auth user should be copied for this work.


## Verification outcome

On 28 December 2026, the exact staging Auth endpoint returned HTTP 422 `anonymous_provider_disabled` during an actual anonymous sign-in attempt. This means the staging provider setting is not currently effective. Confirm the selected project name is **Get Order Staging** and its ref is `tycwwuzagdrfuidhbrqg`, then enable/save **Allow anonymous sign-ins** there.

Do not enable or change anything in production. No Auth users were created by the failed attempt, and the temporary SQL fixture records were removed.
