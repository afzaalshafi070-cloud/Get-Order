-- Get Order: close remaining branch-boundary gaps in rider lifecycle.
-- Staging-only. Do not run against production.

CREATE OR REPLACE FUNCTION public.assign_order_to_rider_impl(
  p_order_id uuid,
  p_rider_id uuid,
  p_offer_timeout_seconds integer DEFAULT 15
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE o public.orders%ROWTYPE; r public.riders%ROWTYPE; s public.sessions%ROWTYPE; ex timestamptz;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  IF o.fulfillment IS DISTINCT FROM 'delivery' THEN RAISE EXCEPTION 'NOT_DELIVERY_ORDER'; END IF;
  IF o.status NOT IN ('pending','cooking') THEN RAISE EXCEPTION 'ORDER_NOT_OPEN'; END IF;

  SELECT * INTO s FROM public.sessions WHERE id=o.session_id;
  IF NOT FOUND OR s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'ORDER_BRANCH_NOT_ACTIVE';
  END IF;

  IF o.assigned_rider_id IS NOT NULL AND o.assignment_status IN ('ASSIGNED','ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.riders existing
      WHERE existing.id=o.assigned_rider_id
        AND existing.restaurant_id=s.restaurant_id
        AND existing.branch_id=s.branch_id
    ) THEN
      RAISE EXCEPTION 'EXISTING_ASSIGNMENT_BRANCH_MISMATCH';
    END IF;
    RETURN jsonb_build_object('ok',false,'reason','already_assigned','rider_id',o.assigned_rider_id);
  END IF;

  SELECT * INTO r FROM public.riders WHERE id=p_rider_id FOR UPDATE;
  IF NOT FOUND OR NOT r.is_active OR r.duty_status<>'AVAILABLE' THEN
    RAISE EXCEPTION 'RIDER_NOT_AVAILABLE';
  END IF;
  IF r.restaurant_id IS DISTINCT FROM s.restaurant_id
     OR r.branch_id IS DISTINCT FROM s.branch_id THEN
    RAISE EXCEPTION 'BRANCH_SCOPE_DENIED';
  END IF;

  IF nullif(btrim(coalesce(o.area_name,'')),'') IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.rider_area_assignments ra
    WHERE ra.rider_id=r.id AND ra.restaurant_id=s.restaurant_id
      AND ra.branch_id=s.branch_id
      AND lower(btrim(ra.area_name))=lower(btrim(o.area_name))
  ) THEN
    RAISE EXCEPTION 'RIDER_AREA_NOT_ASSIGNED';
  END IF;

  ex:=now()+make_interval(secs=>greatest(5,least(coalesce(p_offer_timeout_seconds,15),120)));
  UPDATE public.orders
  SET assigned_rider_id=r.id,assigned_at=now(),assignment_status='ASSIGNED',
      offer_expires_at=ex,updated_at=now()
  WHERE id=o.id;

  UPDATE public.riders
  SET duty_status='ASSIGNED',last_assigned_at=now(),last_seen_at=now(),updated_at=now()
  WHERE id=r.id;

  INSERT INTO public.rider_assignment_history(
    order_id,rider_id,restaurant_id,session_id,area_name,status,assigned_at,offer_expires_at
  )
  VALUES(o.id,r.id,r.restaurant_id,o.session_id,o.area_name,'ASSIGNED',now(),ex);

  RETURN jsonb_build_object('ok',true,'order_id',o.id,'rider_id',r.id,'branch_id',s.branch_id,'offer_expires_at',ex);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dispatch_delivery_order_impl(
  p_order_id uuid,
  p_offer_timeout_seconds integer DEFAULT 15
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE o public.orders%ROWTYPE; s public.sessions%ROWTYPE; v_rider_id uuid; v_existing_branch uuid;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'reason','order_not_found'); END IF;
  IF o.fulfillment IS DISTINCT FROM 'delivery' THEN RETURN jsonb_build_object('ok',false,'reason','not_delivery'); END IF;

  SELECT * INTO s FROM public.sessions WHERE id=o.session_id;
  IF NOT FOUND OR s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_not_active');
  END IF;

  IF o.assigned_rider_id IS NOT NULL THEN
    SELECT r.branch_id INTO v_existing_branch
    FROM public.riders r WHERE r.id=o.assigned_rider_id AND r.restaurant_id=s.restaurant_id;
    IF v_existing_branch IS DISTINCT FROM s.branch_id THEN
      RETURN jsonb_build_object('ok',false,'reason','existing_assignment_branch_mismatch');
    END IF;
    RETURN jsonb_build_object('ok',true,'reason','already_assigned','rider_id',o.assigned_rider_id);
  END IF;

  v_rider_id:=public.pick_fair_rider_for_branch(s.restaurant_id,s.branch_id,o.area_name);
  IF v_rider_id IS NULL THEN
    RETURN jsonb_build_object('ok',false,'reason','no_available_branch_rider');
  END IF;

  RETURN public.assign_order_to_rider_impl(o.id,v_rider_id,p_offer_timeout_seconds);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_accept_order(p_portal_token text,p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','vault','pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; o public.orders%ROWTYPE; s public.sessions%ROWTYPE;
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND restaurant_id=ps.restaurant_id AND is_active=true;
  IF NOT FOUND OR r.branch_id IS NULL THEN RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED'; END IF;

  SELECT o.* INTO o
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.id=p_order_id AND o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id AND s.branch_id=r.branch_id
  FOR UPDATE OF o;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_ASSIGNED_TO_YOU'; END IF;

  UPDATE public.orders SET assignment_status='ACCEPTED',updated_at=now() WHERE id=o.id;
  UPDATE public.riders SET duty_status='ACCEPTED',last_accepted_at=now(),last_seen_at=now(),updated_at=now() WHERE id=ps.rider_id;
  UPDATE public.rider_assignment_history SET status='ACCEPTED',accepted_at=now()
   WHERE order_id=o.id AND rider_id=ps.rider_id AND status='ASSIGNED';
  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;
  RETURN jsonb_build_object('ok',true,'order_id',o.id,'assignment_status','ACCEPTED');
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_set_order_status(
  p_portal_token text,p_order_id uuid,p_status text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','vault','pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; o public.orders%ROWTYPE;
  v_status text:=upper(trim(coalesce(p_status,'')));
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;
  IF v_status NOT IN ('PICKING_UP','OUT_FOR_DELIVERY') THEN RAISE EXCEPTION 'INVALID_STATUS'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND restaurant_id=ps.restaurant_id AND is_active=true;
  IF NOT FOUND OR r.branch_id IS NULL THEN RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED'; END IF;

  SELECT o.* INTO o
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.id=p_order_id AND o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id AND s.branch_id=r.branch_id
  FOR UPDATE OF o;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_ASSIGNED_TO_YOU'; END IF;

  IF o.assignment_status=v_status THEN
    RETURN jsonb_build_object('ok',true,'order_id',o.id,'assignment_status',v_status,'unchanged',true);
  END IF;

  IF NOT (
    (v_status='PICKING_UP' AND o.assignment_status='ACCEPTED')
    OR (v_status='OUT_FOR_DELIVERY' AND o.assignment_status IN ('ACCEPTED','PICKING_UP'))
  ) THEN
    RAISE EXCEPTION 'INVALID_STATUS_TRANSITION';
  END IF;

  UPDATE public.orders SET assignment_status=v_status,updated_at=now() WHERE id=o.id;
  UPDATE public.riders SET duty_status=v_status,last_seen_at=now(),updated_at=now() WHERE id=ps.rider_id;
  UPDATE public.rider_assignment_history SET status=v_status
   WHERE order_id=o.id AND rider_id=ps.rider_id AND status NOT IN ('DELIVERED','CANCELLED');
  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;
  RETURN jsonb_build_object('ok',true,'order_id',o.id,'assignment_status',v_status);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_mark_delivered(
  p_portal_token text,p_order_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','vault','pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; o public.orders%ROWTYPE;
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND restaurant_id=ps.restaurant_id AND is_active=true;
  IF NOT FOUND OR r.branch_id IS NULL THEN RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED'; END IF;

  SELECT o.* INTO o
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.id=p_order_id AND o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id AND s.branch_id=r.branch_id
  FOR UPDATE OF o;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_ASSIGNED_TO_YOU'; END IF;

  IF o.delivery_verification_required
     AND NOT EXISTS(SELECT 1 FROM public.order_delivery_pins p WHERE p.order_id=o.id AND p.used_at IS NOT NULL) THEN
    RAISE EXCEPTION 'DELIVERY_PIN_REQUIRED';
  END IF;

  UPDATE public.orders SET status='served',assignment_status='DELIVERED',updated_at=now() WHERE id=o.id;
  UPDATE public.riders
  SET duty_status='AVAILABLE',last_delivered_at=now(),last_available_at=now(),
      last_seen_at=now(),deliveries_completed_count=deliveries_completed_count+1,updated_at=now()
  WHERE id=ps.rider_id;
  UPDATE public.rider_assignment_history
  SET status='DELIVERED',completed_at=now()
  WHERE order_id=o.id AND rider_id=ps.rider_id AND status NOT IN ('DELIVERED','CANCELLED');
  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;
  PERFORM public.dispatch_waiting_deliveries(ps.restaurant_id,50);
  RETURN jsonb_build_object('ok',true,'order_id',o.id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_verify_delivery_pin(
  p_portal_token text,p_order_id uuid,p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','vault','pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; o public.orders%ROWTYPE;
  op public.order_payments%ROWTYPE; pin_row public.order_delivery_pins%ROWTYPE;
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
  v_pin text:=trim(coalesce(p_pin,'')); v_left int;
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;
  IF v_pin !~ '^[0-9]{5}$' THEN RETURN jsonb_build_object('ok',false,'error','INVALID_VERIFICATION_CODE'); END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND restaurant_id=ps.restaurant_id AND is_active=true;
  IF NOT FOUND OR r.branch_id IS NULL THEN RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED'; END IF;

  SELECT o.* INTO o
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.id=p_order_id AND o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id AND s.branch_id=r.branch_id
  FOR UPDATE OF o;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_ASSIGNED_TO_YOU'; END IF;
  IF o.fulfillment IS DISTINCT FROM 'delivery' THEN RAISE EXCEPTION 'NOT_DELIVERY_ORDER'; END IF;
  IF o.assignment_status NOT IN ('ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') THEN RAISE EXCEPTION 'ORDER_NOT_READY_FOR_DELIVERY'; END IF;

  SELECT * INTO op FROM public.order_payments WHERE order_id=o.id;
  IF FOUND AND op.status<>'VERIFIED' THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;

  SELECT * INTO pin_row FROM public.order_delivery_pins
  WHERE order_id=o.id AND used_at IS NULL AND invalidated_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PIN_NOT_ISSUED'; END IF;
  IF pin_row.expires_at<=now() THEN RETURN jsonb_build_object('ok',false,'error','PIN_EXPIRED'); END IF;
  IF pin_row.attempts>=pin_row.max_attempts THEN RETURN jsonb_build_object('ok',false,'error','PIN_LOCKED'); END IF;

  UPDATE public.order_delivery_pins SET attempts=attempts+1 WHERE id=pin_row.id;
  pin_row.attempts:=pin_row.attempts+1;

  IF extensions.crypt(v_pin,pin_row.pin_hash)<>pin_row.pin_hash THEN
    PERFORM public._payment_audit(o.id,ps.restaurant_id,'DELIVERY_PIN_FAILED',NULL,NULL,'rider',auth.uid(),NULL,NULL,NULL);
    v_left:=greatest(pin_row.max_attempts-pin_row.attempts,0);
    RETURN jsonb_build_object('ok',false,'error',case when v_left=0 then 'PIN_LOCKED' else 'INVALID_VERIFICATION_CODE' end,'attempts_remaining',v_left);
  END IF;

  UPDATE public.order_delivery_pins SET used_at=now(),rider_id=ps.rider_id WHERE id=pin_row.id;
  UPDATE public.orders
  SET status='served',assignment_status='DELIVERED',delivered_at=coalesce(delivered_at,now()),updated_at=now()
  WHERE id=o.id;
  UPDATE public.riders
  SET duty_status='AVAILABLE',last_delivered_at=now(),last_available_at=now(),
      last_seen_at=now(),deliveries_completed_count=deliveries_completed_count+1,updated_at=now()
  WHERE id=ps.rider_id;
  UPDATE public.rider_assignment_history SET status='DELIVERED',completed_at=now()
  WHERE order_id=o.id AND rider_id=ps.rider_id AND status NOT IN ('DELIVERED','CANCELLED');
  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;
  PERFORM public._payment_audit(o.id,ps.restaurant_id,'DELIVERY_VERIFIED',NULL,NULL,'rider',auth.uid(),NULL,NULL,NULL);
  PERFORM public.dispatch_waiting_deliveries(ps.restaurant_id,50);
  RETURN jsonb_build_object('ok',true,'order_id',o.id,'message','Delivery Successfully Verified');
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_set_duty(
  p_portal_token text,p_duty_status text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','vault','pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; v_active_status text;
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  IF p_duty_status NOT IN ('OFF_DUTY','AVAILABLE') THEN RAISE EXCEPTION 'INVALID_DUTY_STATUS'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND restaurant_id=ps.restaurant_id AND is_active=true
  FOR UPDATE;
  IF NOT FOUND OR r.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=r.branch_id AND b.restaurant_id=r.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  SELECT o.assignment_status INTO v_active_status
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id
    AND s.branch_id=r.branch_id
    AND o.fulfillment='delivery'
    AND lower(coalesce(o.status,'')) IN ('pending','cooking')
    AND o.assignment_status IN ('ASSIGNED','ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY')
  ORDER BY CASE o.assignment_status
    WHEN 'OUT_FOR_DELIVERY' THEN 4 WHEN 'PICKING_UP' THEN 3
    WHEN 'ACCEPTED' THEN 2 WHEN 'ASSIGNED' THEN 1 ELSE 0 END DESC,
    o.created_at DESC
  LIMIT 1;

  IF v_active_status IS NOT NULL THEN
    IF p_duty_status='OFF_DUTY' THEN RAISE EXCEPTION 'DUTY_BLOCKED_ASSIGNED_ORDER'; END IF;
    UPDATE public.riders SET duty_status=v_active_status,last_seen_at=now(),updated_at=now() WHERE id=r.id;
    UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;
    RETURN jsonb_build_object('ok',true,'duty_status',v_active_status);
  END IF;

  UPDATE public.riders
  SET duty_status=p_duty_status,
      last_available_at=CASE WHEN p_duty_status='AVAILABLE' THEN now() ELSE last_available_at END,
      last_seen_at=now(),updated_at=now()
  WHERE id=r.id;
  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;

  IF p_duty_status='AVAILABLE' THEN
    PERFORM public.dispatch_waiting_deliveries(ps.restaurant_id,50);
  END IF;

  SELECT duty_status INTO v_active_status FROM public.riders WHERE id=r.id;
  RETURN jsonb_build_object('ok',true,'duty_status',v_active_status);
END;
$function$;

CREATE OR REPLACE FUNCTION public.customer_order_rider_public(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE o public.orders%ROWTYPE; r public.riders%ROWTYPE; s public.sessions%ROWTYPE; uid uuid:=auth.uid();
BEGIN
  SELECT * INTO o FROM public.orders
  WHERE id=p_order_id AND customer_user_id=uid;
  IF NOT FOUND OR o.assigned_rider_id IS NULL THEN RETURN NULL; END IF;

  SELECT * INTO s FROM public.sessions WHERE id=o.session_id;
  IF NOT FOUND OR s.branch_id IS NULL THEN RETURN NULL; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=o.assigned_rider_id AND restaurant_id=s.restaurant_id
    AND branch_id=s.branch_id AND is_active=true;
  IF NOT FOUND THEN RETURN NULL; END IF;

  RETURN jsonb_build_object(
    'name',r.full_name,'phone',r.phone,'whatsapp',r.whatsapp,'photo_url',r.photo_url,
    'bike_number',r.bike_number,'avg_rating',public.rider_avg_rating(r.rating_sum,r.rating_count),
    'rating_count',r.rating_count,'lat',o.rider_lat,'lng',o.rider_lng
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.customer_rate_rider(p_order_id uuid,p_stars integer)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_uid uuid:=auth.uid();
  v_stars int:=greatest(1,least(5,coalesce(p_stars,0)));
  v_inserted int:=0; v_restaurant_id text; v_branch_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED'; END IF;
  IF v_stars<1 THEN RAISE EXCEPTION 'INVALID_RATING'; END IF;

  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  IF v_order.customer_user_id IS DISTINCT FROM v_uid THEN RAISE EXCEPTION 'NOT_YOUR_ORDER'; END IF;
  IF v_order.assigned_rider_id IS NULL THEN RAISE EXCEPTION 'NO_RIDER_ASSIGNED'; END IF;
  IF v_order.status IS DISTINCT FROM 'served' THEN RAISE EXCEPTION 'RATE_AFTER_DELIVERY'; END IF;

  SELECT restaurant_id,branch_id INTO v_restaurant_id,v_branch_id
  FROM public.sessions WHERE id=v_order.session_id;
  IF v_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.riders r
    WHERE r.id=v_order.assigned_rider_id
      AND r.restaurant_id=v_restaurant_id
      AND r.branch_id=v_branch_id
  ) THEN
    RAISE EXCEPTION 'RIDER_BRANCH_MISMATCH';
  END IF;

  INSERT INTO public.rider_ratings(order_id,rider_id,restaurant_id,customer_user_id,stars)
  VALUES(p_order_id,v_order.assigned_rider_id,v_restaurant_id,v_uid,v_stars)
  ON CONFLICT(order_id) DO NOTHING;
  GET DIAGNOSTICS v_inserted=ROW_COUNT;
  IF v_inserted=0 THEN RETURN jsonb_build_object('ok',false,'reason','already_rated'); END IF;

  UPDATE public.riders
  SET rating_sum=rating_sum+v_stars,rating_count=rating_count+1,updated_at=now()
  WHERE id=v_order.assigned_rider_id;
  UPDATE public.orders SET rating=v_stars,updated_at=now() WHERE id=p_order_id;
  RETURN jsonb_build_object('ok',true,'stars',v_stars);
END;
$function$;

-- Legacy rider delivery override is retained, but a rider identity must match the order branch.
CREATE OR REPLACE FUNCTION public.rider_mark_delivered(p_order_id uuid,p_rider_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE v_session uuid; v_restaurant text; v_branch uuid;
BEGIN
  SELECT o.session_id,s.restaurant_id,s.branch_id
  INTO v_session,v_restaurant,v_branch
  FROM public.orders o JOIN public.sessions s ON s.id=o.session_id
  WHERE o.id=p_order_id;
  IF v_session IS NULL THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;

  IF NOT (
    EXISTS (
      SELECT 1 FROM public.riders r
      WHERE r.id=p_rider_id AND r.auth_user_id=auth.uid()
        AND r.restaurant_id=v_restaurant AND r.branch_id=v_branch AND v_branch IS NOT NULL
    )
    OR EXISTS (
      SELECT 1 FROM public.rider_portal_sessions ps
      JOIN public.riders r ON r.id=ps.rider_id
      WHERE ps.rider_id=p_rider_id AND ps.auth_user_id=auth.uid()
        AND ps.restaurant_id=v_restaurant AND r.branch_id=v_branch AND v_branch IS NOT NULL
        AND ps.revoked_at IS NULL AND ps.last_seen_at>now()-interval '30 days'
    )
    OR public.is_staff_user_for_session(v_session)
  ) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED';
  END IF;

  RETURN public.rider_mark_delivered_impl(p_order_id,p_rider_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_mark_delivered_impl(p_order_id uuid,p_rider_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_session public.sessions%ROWTYPE; v_rider public.riders%ROWTYPE;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  IF v_order.assigned_rider_id IS DISTINCT FROM p_rider_id THEN RAISE EXCEPTION 'NOT_ASSIGNED_RIDER'; END IF;

  SELECT * INTO v_session FROM public.sessions WHERE id=v_order.session_id;
  SELECT * INTO v_rider FROM public.riders WHERE id=p_rider_id;
  IF v_session.branch_id IS NULL OR v_rider.branch_id IS DISTINCT FROM v_session.branch_id
     OR v_rider.restaurant_id IS DISTINCT FROM v_session.restaurant_id THEN
    RAISE EXCEPTION 'BRANCH_SCOPE_DENIED';
  END IF;

  UPDATE public.orders
  SET status='served',assignment_status='DELIVERED',updated_at=now()
  WHERE id=p_order_id;

  UPDATE public.riders
  SET duty_status='AVAILABLE',last_delivered_at=now(),last_available_at=now(),
      deliveries_completed_count=deliveries_completed_count+1,updated_at=now()
  WHERE id=p_rider_id;

  UPDATE public.rider_assignment_history
  SET status='DELIVERED',completed_at=now()
  WHERE order_id=p_order_id AND rider_id=p_rider_id
    AND status NOT IN ('DELIVERED','CANCELLED','REASSIGNED');

  RETURN jsonb_build_object('ok',true);
END;
$function$;
