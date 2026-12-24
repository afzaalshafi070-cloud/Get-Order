-- Get Order security hardening
-- Date: 2026-12-24
-- Purpose: Retire the legacy PIN-change RPC that authenticated callers could
-- invoke using only the old restaurant PIN. The current frontend uses
-- staff_change_pin(uuid,text,text,text), which checks the authenticated staff
-- session and tab lease. No frontend files or UI are changed.
--
-- Apply to Supabase SQL Editor if restoring from a backup:

revoke execute on function public.restaurant_change_pin(text,text,text) from public;
revoke execute on function public.restaurant_change_pin(text,text,text) from anon;
revoke execute on function public.restaurant_change_pin(text,text,text) from authenticated;
grant execute on function public.restaurant_change_pin(text,text,text) to service_role;

-- Verified after live migration:
-- anon: false
-- authenticated: false
-- service_role: true
