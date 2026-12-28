-- Staging-only branch-explicit automatic dispatch; fail closed when caller branch is ambiguous.
CREATE OR REPLACE FUNCTION public.dispatch_waiting_deliveries_for_branch(
  p_restaurant_id text,p_branch_id uuid,p_limit integer DEFAULT 25
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE rec record; n int:=0; result jsonb:='[]'::jsonb; x jsonb;
BEGIN
  IF p_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=p_branch_id AND b.restaurant_id=btrim(p_restaurant_id) AND b.is_active=true
  ) THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_not_active','branch_id',p_branch_id,'processed',0,'results','[]'::jsonb);
  END IF;

  FOR rec IN
    SELECT o.id
    FROM public.orders o
    JOIN public.sessions s ON s.id=o.session_id
    WHERE s.restaurant_id=btrim(p_restaurant_id)
      AND s.branch_id=p_branch_id
      AND s.is_active=true
      AND o.fulfillment='delivery'
      AND o.status IN ('pending','cooking')
      AND o.assigned_rider_id IS NULL
    ORDER BY o.created_at ASC
    LIMIT greatest(1,least(coalesce(p_limit,25),100))
  LOOP
    x:=public.dispatch_delivery_order(rec.id,15);
    result:=result||jsonb_build_array(x);
    n:=n+1;
  END LOOP;

  RETURN jsonb_build_object('ok',true,'branch_id',p_branch_id,'processed',n,'results',result);
END;
$function$;

REVOKE ALL ON FUNCTION public.dispatch_waiting_deliveries_for_branch(text,uuid,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.dispatch_waiting_deliveries_for_branch(text,uuid,integer) TO service_role;

CREATE OR REPLACE FUNCTION public.dispatch_waiting_deliveries_impl(
  p_restaurant_id text,p_limit integer DEFAULT 25
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','pg_temp'
AS $function$
DECLARE
  v_branches uuid[];
  v_branch_id uuid;
BEGIN
  -- Never guess a branch from last_seen when one identity has multiple active tabs.
  SELECT array_agg(DISTINCT s.branch_id)
  INTO v_branches
  FROM public.staff_access sa
  JOIN public.sessions s ON s.id=sa.session_id
  WHERE sa.user_id=auth.uid()
    AND s.restaurant_id=btrim(p_restaurant_id)
    AND s.is_active=true
    AND s.branch_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.restaurant_branches b
      WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
    );

  IF coalesce(cardinality(v_branches),0)>1 THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_selection_required','processed',0,'results','[]'::jsonb);
  END IF;
  IF coalesce(cardinality(v_branches),0)=1 THEN
    v_branch_id:=v_branches[1];
  END IF;

  IF v_branch_id IS NULL THEN
    SELECT array_agg(DISTINCT r.branch_id)
    INTO v_branches
    FROM public.rider_portal_sessions ps
    JOIN public.riders r ON r.id=ps.rider_id
    WHERE ps.auth_user_id=auth.uid()
      AND ps.restaurant_id=btrim(p_restaurant_id)
      AND ps.revoked_at IS NULL
      AND ps.last_seen_at>now()-interval '30 days'
      AND r.is_active=true
      AND r.branch_id IS NOT NULL;

    IF coalesce(cardinality(v_branches),0)>1 THEN
      RETURN jsonb_build_object('ok',false,'reason','branch_selection_required','processed',0,'results','[]'::jsonb);
    END IF;
    IF coalesce(cardinality(v_branches),0)=1 THEN v_branch_id:=v_branches[1]; END IF;
  END IF;

  IF v_branch_id IS NULL THEN
    SELECT array_agg(DISTINCT s.branch_id)
    INTO v_branches
    FROM public.rider_access ra
    JOIN public.sessions s ON s.id=ra.session_id
    WHERE ra.user_id=auth.uid()
      AND s.restaurant_id=btrim(p_restaurant_id)
      AND s.is_active=true
      AND s.branch_id IS NOT NULL;

    IF coalesce(cardinality(v_branches),0)>1 THEN
      RETURN jsonb_build_object('ok',false,'reason','branch_selection_required','processed',0,'results','[]'::jsonb);
    END IF;
    IF coalesce(cardinality(v_branches),0)=1 THEN v_branch_id:=v_branches[1]; END IF;
  END IF;

  IF v_branch_id IS NULL THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_not_selected','processed',0,'results','[]'::jsonb);
  END IF;

  RETURN public.dispatch_waiting_deliveries_for_branch(p_restaurant_id,v_branch_id,p_limit);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_mark_delivered(p_portal_token text, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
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
  PERFORM public.dispatch_waiting_deliveries_for_branch(ps.restaurant_id,r.branch_id,50);
  RETURN jsonb_build_object('ok',true,'order_id',o.id);
END;
$function$;


CREATE OR REPLACE FUNCTION public.rider_portal_set_duty(p_portal_token text, p_duty_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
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
    PERFORM public.dispatch_waiting_deliveries_for_branch(ps.restaurant_id,r.branch_id,50);
  END IF;

  SELECT duty_status INTO v_active_status FROM public.riders WHERE id=r.id;
  RETURN jsonb_build_object('ok',true,'duty_status',v_active_status);
END;
$function$;


CREATE OR REPLACE FUNCTION public.rider_portal_verify_delivery_pin(p_portal_token text, p_order_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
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
  PERFORM public.dispatch_waiting_deliveries_for_branch(ps.restaurant_id,r.branch_id,50);
  RETURN jsonb_build_object('ok',true,'order_id',o.id,'message','Delivery Successfully Verified');
END;
$function$;


CREATE OR REPLACE FUNCTION public.staff_set_rider_duty(p_session_id uuid, p_tab_secret text, p_rider_id uuid, p_duty_status text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE s public.sessions%ROWTYPE; ok boolean:=false;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF p_duty_status NOT IN ('OFF_DUTY','AVAILABLE') THEN RAISE EXCEPTION 'INVALID_DUTY_STATUS'; END IF;
  IF s.branch_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.restaurant_branches b WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active) THEN RAISE EXCEPTION 'BRANCH_NOT_SELECTED'; END IF;

  UPDATE public.riders
  SET duty_status=p_duty_status,
      last_available_at=CASE WHEN p_duty_status='AVAILABLE' THEN now() ELSE last_available_at END,
      last_seen_at=now(),updated_at=now()
  WHERE id=p_rider_id
    AND restaurant_id=s.restaurant_id
    AND branch_id=s.branch_id
    AND is_active=true
    AND duty_status IN ('OFF_DUTY','AVAILABLE');

  ok := FOUND;

  IF ok AND p_duty_status='AVAILABLE' THEN
    PERFORM public.dispatch_waiting_deliveries_for_branch(s.restaurant_id,s.branch_id,25);
  END IF;

  RETURN ok;
END;
$function$;

