-- Get Order security hardening, 2026-12-24.
-- Applied to the live Supabase project as migration:
-- harden_customer_review_and_retire_legacy_order_rpcs
--
-- The active customer portal submits reviews only for a customer's own served
-- order. Enforce ownership in the database, not just in the UI.
CREATE OR REPLACE FUNCTION public.customer_submit_restaurant_review(
  p_restaurant_id text,
  p_qr_secret text,
  p_table_id text,
  p_order_id uuid,
  p_stars integer,
  p_review_text text DEFAULT '',
  p_display_name text DEFAULT 'Customer'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_session_id uuid;
  v_review_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF p_stars IS NULL OR p_stars NOT BETWEEN 1 AND 5 THEN
    RAISE EXCEPTION 'Invalid rating';
  END IF;
  IF length(coalesce(p_review_text, '')) > 500 THEN
    RAISE EXCEPTION 'Review is too long';
  END IF;

  SELECT s.id INTO v_session_id
  FROM public.sessions s
  WHERE s.restaurant_id = trim(p_restaurant_id)
    AND s.qr_secret = trim(p_qr_secret)
    AND s.is_active = true
  LIMIT 1;

  IF v_session_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer session';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.customer_access ca
    JOIN public.orders o
      ON o.session_id = ca.session_id
     AND o.table_id = ca.table_id
    WHERE ca.session_id = v_session_id
      AND ca.table_id = trim(p_table_id)
      AND ca.user_id = v_uid
      AND o.id = p_order_id
      AND o.customer_user_id = v_uid
      AND o.status = 'served'
  ) THEN
    RAISE EXCEPTION 'Only your own completed order can be reviewed';
  END IF;

  INSERT INTO public.restaurant_reviews(
    restaurant_id, order_id, customer_user_id,
    display_name, stars, review_text
  )
  VALUES (
    trim(p_restaurant_id), p_order_id, v_uid,
    left(coalesce(nullif(trim(p_display_name), ''), 'Customer'), 60),
    p_stars, trim(coalesce(p_review_text, ''))
  )
  RETURNING id INTO v_review_id;

  RETURN v_review_id;
EXCEPTION
  WHEN unique_violation THEN
    RAISE EXCEPTION 'This order has already been reviewed';
END;
$function$;

-- Retire QR-secret-only legacy RPCs not called by the current frontend.
-- Active frontend uses place_customer_order_with_location and
-- customer_rate_order(uuid, integer).
REVOKE EXECUTE ON FUNCTION public.customer_place_order(text, text, text, jsonb, text, text, text, text, text, text)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.customer_rate_order(text, text, text, uuid, integer)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.customer_get_orders(text, text, text)
  FROM PUBLIC, anon, authenticated;
