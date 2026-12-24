-- Get Order brand configuration update (2026-12-24)
-- Applied to production Supabase project vawynibsdxjppcaibdvo.
-- This changes only the public product/company label. It does not change
-- subscription pricing, trial duration, support contact, or delivery PIN rollout.
UPDATE public.app_settings
SET value = 'Get Order'
WHERE key = 'company_name';

-- Verify:
-- SELECT key, value FROM public.app_settings WHERE key = 'company_name';
