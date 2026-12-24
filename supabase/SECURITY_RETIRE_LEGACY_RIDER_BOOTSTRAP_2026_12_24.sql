-- Get Order security hardening
-- Date: 2026-12-24
-- Purpose: Retire the legacy rider_bootstrap RPC from client roles.
--
-- Current Rider Portal authentication uses:
--   rider_portal_login(p_restaurant_id, p_link_token, p_pin)
-- Staff creates/regenerates rider links through the staff_* rider management
-- RPCs. Repository frontend code does not call rider_bootstrap.
--
-- rider_bootstrap accepted a shared session rider_secret and allowed any
-- authenticated anonymous user who obtained that secret to create rider_access
-- for an arbitrary area name. The current token + PIN flow supersedes it.
--
-- Keep service_role access for controlled maintenance, remove client access.

REVOKE ALL ON FUNCTION public.rider_bootstrap(text, text, text)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.rider_bootstrap(text, text, text)
  TO service_role;

-- Verification:
-- anon/authenticated: EXECUTE = false
-- service_role: EXECUTE = true
-- search_path remains pinned to public, extensions, pg_temp
