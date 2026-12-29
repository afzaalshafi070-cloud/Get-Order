-- Remove ONLY the disposable CI fixture from isolated staging.
-- This does not touch production and contains no production identifiers.

BEGIN;
DELETE FROM public.order_payments WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.alerts
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.orders
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.customer_access
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');

DELETE FROM public.rider_portal_sessions
 WHERE rider_id IN (SELECT id FROM public.riders WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.rider_portal_links
 WHERE rider_id IN (SELECT id FROM public.riders WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.rider_area_assignments WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.rider_availability
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.rider_assignment_history WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.rider_invitations WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.rider_ratings
 WHERE rider_id IN (SELECT id FROM public.riders WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.riders WHERE restaurant_id='get-order-mb-ci-20261229c';

DELETE FROM public.staff_access
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.recipes
 WHERE menu_item_id IN (SELECT id FROM public.menu_items WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c'))
    OR raw_material_id IN (SELECT id FROM public.raw_materials WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c'));
DELETE FROM public.delivery_areas
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.menu_items
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.deals
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.raw_materials
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.overheads
 WHERE session_id IN (SELECT id FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c');
DELETE FROM public.sessions WHERE restaurant_id='get-order-mb-ci-20261229c';

DELETE FROM public.branch_delivery_areas WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.branch_requests WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.restaurant_branches WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.activation_codes WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.restaurant_plans WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.restaurant_settings WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.payments WHERE restaurant_id='get-order-mb-ci-20261229c';
DELETE FROM public.restaurants WHERE id='get-order-mb-ci-20261229c';

DELETE FROM auth.users WHERE raw_user_meta_data->>'fixture_id'='get-order-mb-ci-20261229c';
DELETE FROM public.rate_limit_counters WHERE bucket_key LIKE 'staff-pin:%';
COMMIT;
