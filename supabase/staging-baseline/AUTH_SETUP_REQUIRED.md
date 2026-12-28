# Staging Auth setup gate

The production application relies on Supabase anonymous sign-ins for staff/customer/rider session identities. The staging Supabase advisor indicates anonymous sign-ins are not currently enabled there, while production has the corresponding advisor warning showing that they are enabled.

## Required one-time staging-only action

Open the **Get Order Staging** project's Auth Providers page:

https://supabase.com/dashboard/project/tycwwuzagdrfuidhbrqg/auth/providers

Enable **Allow anonymous sign-ins**. Do not change the production project's Auth settings.

This toggle cannot be changed through the Supabase database migration tools connected in this session. After enabling it, the staging Auth API can be verified with a fresh anonymous sign-in, then integration tests can use synthetic identities.

No email/password provider, SMTP credentials, social provider, or production Auth user should be copied for this work.
