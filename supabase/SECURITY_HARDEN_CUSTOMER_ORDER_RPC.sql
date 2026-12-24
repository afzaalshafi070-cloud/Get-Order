-- Security hardening: retire the legacy QR-secret-only order lookup RPC.
--
-- The current customer portal does not call customer_get_orders().
-- That function returned up to 20 complete order rows for a table after
-- validating only the restaurant QR secret and table ID. Because anonymous
-- Supabase sign-ins use the authenticated database role, any customer with
-- that public QR URL could call this SECURITY DEFINER function and potentially
-- read other customers' orders for the same table.
--
-- The current customer portal uses customer_lookup_orders(), which checks
-- auth.uid(), customer_access, the customer token, and requested order IDs.
--
-- Keep the legacy function for rollback/history, but remove execution access
-- from client roles. service_role retains access for trusted server-side use.
REVOKE EXECUTE ON FUNCTION public.customer_get_orders(text, text, text)
  FROM PUBLIC, anon, authenticated;

-- Verification query:
-- SELECT
--   has_function_privilege('anon',
--     'public.customer_get_orders(text,text,text)', 'EXECUTE') AS anon_can_execute,
--   has_function_privilege('authenticated',
--     'public.customer_get_orders(text,text,text)', 'EXECUTE') AS authenticated_can_execute,
--   has_function_privilege('service_role',
--     'public.customer_get_orders(text,text,text)', 'EXECUTE') AS service_role_can_execute;
-- Expected: false, false, true.
