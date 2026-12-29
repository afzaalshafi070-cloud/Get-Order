-- Get Order: staging-only branch-scoped rider authorization and dispatch.
-- Destination: isolated Supabase project tycwwuzagdrfuidhbrqg.
-- This migration MUST NOT be run against production.
-- Customer checkout continues to use session-owned delivery_areas unchanged.

-- Assignment uniqueness is scoped to rider + branch + normalized area.
ALTER TABLE public.rider_area_assignments
  DROP CONSTRAINT IF EXISTS rider_area_assignments_rider_id_area_name_key;

CREATE UNIQUE INDEX IF NOT EXISTS rider_area_assignments_rider_branch_area_uidx
  ON public.rider_area_assignments
    (rider_id, branch_id, lower(btrim(area_name)))
  WHERE branch_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.staff_list_branch_rider_areas(
  p_session_id uuid,
  p_tab_secret text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  s public.sessions%ROWTYPE;
  v_areas jsonb;
BEGIN
  s := public.assert_staff_for_session(p_session_id, p_tab_secret);

  IF s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_NOT_SELECTED';
  END IF;

  SELECT coalesce(
    jsonb_agg(x.area_name ORDER BY x.area_name),
    '[]'::jsonb
  )
  INTO v_areas
  FROM (
    SELECT min(btrim(da.name)) AS area_name
    FROM public.delivery_areas da
    JOIN public.sessions ds ON ds.id=da.session_id
    WHERE ds.restaurant_id=s.restaurant_id
      AND ds.branch_id=s.branch_id
      AND ds.is_active=true
      AND nullif(btrim(coalesce(da.name,'')),'') IS NOT NULL
    GROUP BY lower(btrim(da.name))
  ) x;

  RETURN v_areas;
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_list_riders(
  p_session_id uuid,
  p_tab_secret text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  s public.sessions%ROWTYPE;
  v_rows jsonb;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF s.branch_id IS NULL THEN
    RAISE EXCEPTION 'BRANCH_NOT_SELECTED';
  END IF;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id',r.id,
    'branch_id',r.branch_id,
    'branch_assignment_required',r.branch_id IS NULL,
    'full_name',r.full_name,
    'phone',r.phone,
    'email',r.email,
    'whatsapp',r.whatsapp,
    'photo_url',r.photo_url,
    'bike_number',r.bike_number,
    'duty_status',r.duty_status,
    'is_active',r.is_active,
    'primary_area',r.primary_area,
    'deliveries_completed_count',r.deliveries_completed_count,
    'avg_rating',public.rider_avg_rating(r.rating_sum,r.rating_count),
    'rating_count',r.rating_count,
    'link_token',l.link_token,
    'link_revoked',coalesce(l.is_revoked,true)
  ) ORDER BY r.created_at),'[]'::jsonb)
  INTO v_rows
  FROM public.riders r
  LEFT JOIN LATERAL (
    SELECT * FROM public.rider_portal_links x
    WHERE x.rider_id=r.id AND x.is_revoked=false
    ORDER BY x.created_at DESC LIMIT 1
  ) l ON true
  WHERE r.restaurant_id=s.restaurant_id
    AND r.is_active=true
    AND (r.branch_id=s.branch_id OR r.branch_id IS NULL);

  RETURN v_rows;
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_create_rider(
  p_session_id uuid,
  p_tab_secret text,
  p_full_name text,
  p_phone text,
  p_pin text,
  p_photo_url text DEFAULT NULL,
  p_email text DEFAULT NULL,
  p_whatsapp text DEFAULT NULL,
  p_primary_area text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE
  s public.sessions%ROWTYPE;
  r public.riders%ROWTYPE;
  link public.rider_portal_links%ROWTYPE;
  token text;
  v_area text := nullif(btrim(coalesce(p_primary_area,'')),'');
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_NOT_SELECTED';
  END IF;

  IF nullif(btrim(coalesce(p_full_name,'')),'') IS NULL THEN
    RAISE EXCEPTION 'RIDER_NAME_REQUIRED';
  END IF;
  IF nullif(btrim(coalesce(p_phone,'')),'') IS NULL THEN
    RAISE EXCEPTION 'RIDER_PHONE_REQUIRED';
  END IF;
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{4,}$' THEN
    RAISE EXCEPTION 'PIN_MUST_BE_AT_LEAST_4_DIGITS';
  END IF;

  IF v_area IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.delivery_areas da
    JOIN public.sessions ds ON ds.id=da.session_id
    WHERE ds.restaurant_id=s.restaurant_id
      AND ds.branch_id=s.branch_id
      AND ds.is_active=true
      AND lower(btrim(da.name))=lower(v_area)
  ) THEN
    RAISE EXCEPTION 'AREA_NOT_CONFIGURED_FOR_BRANCH';
  END IF;

  INSERT INTO public.riders(
    restaurant_id,branch_id,full_name,phone,pin_hash,photo_url,email,
    whatsapp,primary_area,duty_status
  )
  VALUES(
    s.restaurant_id,s.branch_id,btrim(p_full_name),btrim(p_phone),
    extensions.crypt(btrim(p_pin),extensions.gen_salt('bf')),
    nullif(btrim(coalesce(p_photo_url,'')),''),
    nullif(btrim(coalesce(p_email,'')),''),
    nullif(btrim(coalesce(p_whatsapp,'')),''),
    v_area,'OFF_DUTY'
  )
  RETURNING * INTO r;

  token := encode(extensions.gen_random_bytes(24),'hex');

  INSERT INTO public.rider_portal_links(rider_id,restaurant_id,link_token,is_revoked)
  VALUES(r.id,s.restaurant_id,token,false)
  RETURNING * INTO link;

  IF v_area IS NOT NULL THEN
    INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    VALUES(r.id,s.restaurant_id,s.branch_id,v_area);
  END IF;

  RETURN jsonb_build_object(
    'ok',true,'rider_id',r.id,'branch_id',r.branch_id,
    'full_name',r.full_name,'phone',r.phone,'whatsapp',r.whatsapp,
    'email',r.email,'primary_area',r.primary_area,'link_token',link.link_token
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_assign_existing_rider(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid,
  p_primary_area text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  s public.sessions%ROWTYPE;
  r public.riders%ROWTYPE;
  v_area text := nullif(btrim(coalesce(p_primary_area,'')),'');
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_NOT_SELECTED';
  END IF;

  SELECT * INTO r
  FROM public.riders
  WHERE id=p_rider_id AND restaurant_id=s.restaurant_id AND is_active=true
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND'; END IF;
  IF r.branch_id IS NOT NULL THEN RAISE EXCEPTION 'RIDER_ALREADY_ASSIGNED_TO_BRANCH'; END IF;
  IF EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.assigned_rider_id=r.id
      AND o.status NOT IN ('served','cancelled')
      AND coalesce(o.assignment_status,'') NOT IN ('DELIVERED','CANCELLED','REASSIGNED')
  ) THEN
    RAISE EXCEPTION 'RIDER_HAS_ACTIVE_ORDERS';
  END IF;

  IF v_area IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.delivery_areas da
    JOIN public.sessions ds ON ds.id=da.session_id
    WHERE ds.restaurant_id=s.restaurant_id
      AND ds.branch_id=s.branch_id
      AND ds.is_active=true
      AND lower(btrim(da.name))=lower(v_area)
  ) THEN
    RAISE EXCEPTION 'AREA_NOT_CONFIGURED_FOR_BRANCH';
  END IF;

  UPDATE public.riders
  SET branch_id=s.branch_id,primary_area=v_area,updated_at=now()
  WHERE id=r.id
  RETURNING * INTO r;

  DELETE FROM public.rider_area_assignments WHERE rider_id=r.id;

  IF v_area IS NOT NULL THEN
    INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    VALUES(r.id,s.restaurant_id,s.branch_id,v_area);
  END IF;

  RETURN jsonb_build_object('ok',true,'rider_id',r.id,'branch_id',r.branch_id,'primary_area',r.primary_area);
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_set_rider_primary_area(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid,
  p_primary_area text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  s public.sessions%ROWTYPE;
  r public.riders%ROWTYPE;
  v_area text := nullif(btrim(coalesce(p_primary_area,'')),'');
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_NOT_SELECTED';
  END IF;

  IF v_area IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.delivery_areas da
    JOIN public.sessions ds ON ds.id=da.session_id
    WHERE ds.restaurant_id=s.restaurant_id
      AND ds.branch_id=s.branch_id
      AND ds.is_active=true
      AND lower(btrim(da.name))=lower(v_area)
  ) THEN
    RAISE EXCEPTION 'AREA_NOT_CONFIGURED_FOR_BRANCH';
  END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=p_rider_id
    AND restaurant_id=s.restaurant_id
    AND branch_id=s.branch_id
    AND is_active=true
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND_IN_BRANCH'; END IF;

  UPDATE public.riders SET primary_area=v_area,updated_at=now()
  WHERE id=r.id;

  DELETE FROM public.rider_area_assignments WHERE rider_id=r.id;

  IF v_area IS NOT NULL THEN
    INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    VALUES(r.id,s.restaurant_id,s.branch_id,v_area);
  END IF;

  RETURN jsonb_build_object('ok',true,'rider_id',r.id,'branch_id',s.branch_id,'primary_area',v_area);
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_deactivate_rider(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE s public.sessions%ROWTYPE;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  UPDATE public.riders
  SET is_active=false,duty_status='OFF_DUTY',updated_at=now()
  WHERE id=p_rider_id
    AND restaurant_id=s.restaurant_id
    AND branch_id=s.branch_id;

  IF NOT FOUND THEN RETURN false; END IF;

  UPDATE public.rider_portal_links
  SET is_revoked=true,revoked_at=now()
  WHERE rider_id=p_rider_id AND restaurant_id=s.restaurant_id AND is_revoked=false;

  UPDATE public.rider_portal_sessions
  SET revoked_at=now()
  WHERE rider_id=p_rider_id AND restaurant_id=s.restaurant_id AND revoked_at IS NULL;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_regenerate_rider_link(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE s public.sessions%ROWTYPE; r public.riders%ROWTYPE; l public.rider_portal_links%ROWTYPE;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  SELECT * INTO r FROM public.riders
  WHERE id=p_rider_id AND restaurant_id=s.restaurant_id AND branch_id=s.branch_id AND is_active=true;
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND_IN_BRANCH'; END IF;

  UPDATE public.rider_portal_links SET is_revoked=true,revoked_at=now()
  WHERE rider_id=r.id AND restaurant_id=s.restaurant_id AND is_revoked=false;
  UPDATE public.rider_portal_sessions SET revoked_at=now()
  WHERE rider_id=r.id AND restaurant_id=s.restaurant_id AND revoked_at IS NULL;

  INSERT INTO public.rider_portal_links(restaurant_id,rider_id)
  VALUES(s.restaurant_id,r.id)
  RETURNING * INTO l;

  RETURN jsonb_build_object('ok',true,'link_token',l.link_token);
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_delete_rider_link(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE s public.sessions%ROWTYPE;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF NOT EXISTS (
    SELECT 1 FROM public.riders r
    WHERE r.id=p_rider_id AND r.restaurant_id=s.restaurant_id AND r.branch_id=s.branch_id
  ) THEN
    RAISE EXCEPTION 'RIDER_NOT_FOUND_IN_BRANCH';
  END IF;

  UPDATE public.rider_portal_links
  SET is_revoked=true,revoked_at=now()
  WHERE rider_id=p_rider_id AND restaurant_id=s.restaurant_id AND is_revoked=false;

  UPDATE public.rider_portal_sessions
  SET revoked_at=now()
  WHERE rider_id=p_rider_id AND restaurant_id=s.restaurant_id AND revoked_at IS NULL;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_set_rider_duty(
  p_session_id uuid,
  p_tab_secret text,
  p_rider_id uuid,
  p_duty_status text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE s public.sessions%ROWTYPE; ok boolean:=false;
BEGIN
  s := public.assert_staff_for_session(p_session_id,p_tab_secret);

  IF p_duty_status NOT IN ('OFF_DUTY','AVAILABLE') THEN RAISE EXCEPTION 'INVALID_DUTY_STATUS'; END IF;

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
    PERFORM public.dispatch_waiting_deliveries(s.restaurant_id,25);
  END IF;

  RETURN ok;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_update_profile(
  p_portal_token text,
  p_full_name text,
  p_phone text,
  p_whatsapp text,
  p_photo_url text,
  p_bike_number text,
  p_primary_area text,
  p_email text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; r public.riders%ROWTYPE; s public.sessions%ROWTYPE;
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  IF length(btrim(coalesce(p_full_name,'')))<2 OR length(btrim(coalesce(p_phone,'')))<5 THEN
    RAISE EXCEPTION 'NAME_AND_PHONE_REQUIRED';
  END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND is_active=true
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND'; END IF;

  IF r.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=r.branch_id AND b.restaurant_id=r.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  -- p_primary_area is deliberately ignored. Only staff assignment RPCs may alter routing.
  UPDATE public.riders
  SET full_name=btrim(p_full_name),
      phone=btrim(p_phone),
      whatsapp=nullif(btrim(coalesce(p_whatsapp,'')),''),
      photo_url=nullif(btrim(coalesce(p_photo_url,'')),''),
      bike_number=nullif(btrim(coalesce(p_bike_number,'')),''),
      email=nullif(btrim(coalesce(p_email,'')),''),
      updated_at=now()
  WHERE id=r.id
  RETURNING * INTO r;

  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;

  SELECT * INTO s FROM public.sessions
  WHERE restaurant_id=r.restaurant_id AND branch_id=r.branch_id AND is_active=true
  ORDER BY created_at DESC LIMIT 1;

  RETURN jsonb_build_object(
    'ok',true,'rider_id',r.id,'branch_id',r.branch_id,
    'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,
    'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,
    'duty_status',r.duty_status,'avg_rating',public.rider_avg_rating(r.rating_sum,r.rating_count),
    'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,
    'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),
    'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_login_impl(
  p_restaurant_id text,
  p_link_token text,
  p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE l public.rider_portal_links%ROWTYPE; r public.riders%ROWTYPE; s public.sessions%ROWTYPE;
  tok text; thash text; uid uuid:=auth.uid();
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED'; END IF;

  SELECT * INTO l FROM public.rider_portal_links
  WHERE restaurant_id=btrim(p_restaurant_id) AND link_token=btrim(p_link_token) AND is_revoked=false;
  IF NOT FOUND THEN RAISE EXCEPTION 'LINK_REVOKED'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=l.rider_id AND restaurant_id=l.restaurant_id AND is_active=true;
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND'; END IF;

  IF r.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=r.branch_id AND b.restaurant_id=r.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  IF r.pin_hash IS NULL OR extensions.crypt(btrim(p_pin),r.pin_hash)<>r.pin_hash THEN
    RAISE EXCEPTION 'INVALID_PIN';
  END IF;

  SELECT * INTO s FROM public.sessions
  WHERE restaurant_id=r.restaurant_id AND branch_id=r.branch_id AND is_active=true
  ORDER BY created_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'NO_ACTIVE_BRANCH_SESSION'; END IF;

  tok:=encode(extensions.gen_random_bytes(32),'hex');
  thash:=encode(extensions.digest(tok,'sha256'),'hex');

  UPDATE public.rider_portal_sessions
  SET revoked_at=now()
  WHERE rider_id=r.id AND auth_user_id=uid AND revoked_at IS NULL;

  INSERT INTO public.rider_portal_sessions(rider_id,restaurant_id,auth_user_id,token_hash)
  VALUES(r.id,r.restaurant_id,uid,thash);

  RETURN jsonb_build_object(
    'ok',true,'portal_token',tok,'rider_id',r.id,'branch_id',r.branch_id,
    'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,
    'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,
    'duty_status',r.duty_status,'avg_rating',public.rider_avg_rating(r.rating_sum,r.rating_count),
    'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,
    'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),
    'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_resume(
  p_restaurant_id text,
  p_link_token text,
  p_portal_token text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; l public.rider_portal_links%ROWTYPE;
  r public.riders%ROWTYPE; s public.sessions%ROWTYPE; uid uuid:=auth.uid();
  thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex');
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED'; END IF;

  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=uid
    AND restaurant_id=btrim(p_restaurant_id)
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  SELECT * INTO l FROM public.rider_portal_links
  WHERE rider_id=ps.rider_id AND restaurant_id=ps.restaurant_id
    AND link_token=btrim(p_link_token) AND is_revoked=false;
  IF NOT FOUND THEN RAISE EXCEPTION 'LINK_REVOKED'; END IF;

  SELECT * INTO r FROM public.riders
  WHERE id=ps.rider_id AND is_active=true;
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_NOT_FOUND'; END IF;

  IF r.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=r.branch_id AND b.restaurant_id=r.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  SELECT * INTO s FROM public.sessions
  WHERE restaurant_id=r.restaurant_id AND branch_id=r.branch_id AND is_active=true
  ORDER BY created_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'NO_ACTIVE_BRANCH_SESSION'; END IF;

  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;

  RETURN jsonb_build_object(
    'ok',true,'rider_id',r.id,'branch_id',r.branch_id,
    'full_name',r.full_name,'phone',r.phone,'email',r.email,'whatsapp',r.whatsapp,
    'photo_url',r.photo_url,'bike_number',r.bike_number,'primary_area',r.primary_area,
    'duty_status',r.duty_status,'avg_rating',public.rider_avg_rating(r.rating_sum,r.rating_count),
    'rating_count',r.rating_count,'deliveries_completed_count',r.deliveries_completed_count,
    'restaurant_id',r.restaurant_id,'restaurant_name',coalesce(s.restaurant_name,r.restaurant_id),
    'logo_url',s.logo_url,'theme',coalesce(s.theme,'{}'::jsonb)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.is_actor_for_session(p_session_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.sessions s
    WHERE s.id=p_session_id AND s.is_active=true
      AND (
        EXISTS (
          SELECT 1 FROM public.staff_access sa
          WHERE sa.session_id=s.id AND sa.user_id=auth.uid()
        )
        OR EXISTS (
          SELECT 1 FROM public.rider_access ra
          WHERE ra.session_id=s.id AND ra.user_id=auth.uid()
        )
        OR EXISTS (
          SELECT 1 FROM public.riders r
          WHERE r.restaurant_id=s.restaurant_id
            AND r.branch_id=s.branch_id
            AND s.branch_id IS NOT NULL
            AND r.auth_user_id=auth.uid()
        )
        OR EXISTS (
          SELECT 1
          FROM public.rider_portal_sessions ps
          JOIN public.riders r ON r.id=ps.rider_id
          WHERE ps.restaurant_id=s.restaurant_id
            AND ps.auth_user_id=auth.uid()
            AND ps.revoked_at IS NULL
            AND ps.last_seen_at>now()-interval '30 days'
            AND r.branch_id=s.branch_id
            AND s.branch_id IS NOT NULL
        )
      )
  );
$function$;

CREATE OR REPLACE FUNCTION public.assign_order_to_rider_impl(
  p_order_id uuid,
  p_rider_id uuid,
  p_offer_timeout_seconds integer DEFAULT 15
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE o public.orders%ROWTYPE; r public.riders%ROWTYPE; s public.sessions%ROWTYPE; ex timestamptz;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  IF o.fulfillment IS DISTINCT FROM 'delivery' THEN RAISE EXCEPTION 'NOT_DELIVERY_ORDER'; END IF;
  IF o.status NOT IN ('pending','cooking') THEN RAISE EXCEPTION 'ORDER_NOT_OPEN'; END IF;
  IF o.assigned_rider_id IS NOT NULL AND o.assignment_status IN ('ASSIGNED','ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') THEN
    RETURN jsonb_build_object('ok',false,'reason','already_assigned','rider_id',o.assigned_rider_id);
  END IF;

  SELECT * INTO s FROM public.sessions WHERE id=o.session_id;
  IF NOT FOUND OR s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'ORDER_BRANCH_NOT_ACTIVE';
  END IF;

  SELECT * INTO r FROM public.riders WHERE id=p_rider_id FOR UPDATE;
  IF NOT FOUND OR NOT r.is_active OR r.duty_status<>'AVAILABLE' THEN RAISE EXCEPTION 'RIDER_NOT_AVAILABLE'; END IF;
  IF r.restaurant_id<>s.restaurant_id OR r.branch_id<>s.branch_id THEN RAISE EXCEPTION 'BRANCH_SCOPE_DENIED'; END IF;

  IF nullif(btrim(coalesce(o.area_name,'')),'') IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.rider_area_assignments ra
    WHERE ra.rider_id=r.id
      AND ra.restaurant_id=s.restaurant_id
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

CREATE OR REPLACE FUNCTION public.pick_fair_rider_for_branch(
  p_restaurant_id text,
  p_branch_id uuid,
  p_area_name text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE v_rider_id uuid; v_area text:=nullif(lower(btrim(coalesce(p_area_name,''))),'');
BEGIN
  IF p_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=p_branch_id AND b.restaurant_id=btrim(p_restaurant_id) AND b.is_active=true
  ) THEN
    RETURN NULL;
  END IF;

  SELECT r.id INTO v_rider_id
  FROM public.riders r
  WHERE r.restaurant_id=btrim(p_restaurant_id)
    AND r.branch_id=p_branch_id
    AND r.is_active=true
    AND r.duty_status='AVAILABLE'
    AND (
      v_area IS NULL
      OR EXISTS (
        SELECT 1 FROM public.rider_area_assignments ra
        WHERE ra.rider_id=r.id
          AND ra.restaurant_id=r.restaurant_id
          AND ra.branch_id=p_branch_id
          AND lower(btrim(ra.area_name))=v_area
      )
    )
  ORDER BY
    CASE WHEN v_area IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.rider_area_assignments ra
      WHERE ra.rider_id=r.id AND ra.branch_id=p_branch_id
        AND lower(btrim(ra.area_name))=v_area
    ) THEN 0 ELSE 1 END,
    r.last_assigned_at NULLS FIRST,
    r.last_delivered_at NULLS FIRST,
    r.deliveries_completed_count ASC,
    r.created_at ASC
  FOR UPDATE SKIP LOCKED
  LIMIT 1;

  RETURN v_rider_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.dispatch_delivery_order_impl(
  p_order_id uuid,
  p_offer_timeout_seconds integer DEFAULT 15
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE o public.orders%ROWTYPE; s public.sessions%ROWTYPE; v_rider_id uuid;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'reason','order_not_found'); END IF;
  IF o.fulfillment IS DISTINCT FROM 'delivery' THEN RETURN jsonb_build_object('ok',false,'reason','not_delivery'); END IF;
  IF o.assigned_rider_id IS NOT NULL THEN RETURN jsonb_build_object('ok',true,'reason','already_assigned','rider_id',o.assigned_rider_id); END IF;

  SELECT * INTO s FROM public.sessions WHERE id=o.session_id;
  IF NOT FOUND OR s.branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=s.branch_id AND b.restaurant_id=s.restaurant_id AND b.is_active=true
  ) THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_not_active');
  END IF;

  v_rider_id:=public.pick_fair_rider_for_branch(s.restaurant_id,s.branch_id,o.area_name);
  IF v_rider_id IS NULL THEN RETURN jsonb_build_object('ok',false,'reason','no_available_branch_rider'); END IF;

  RETURN public.assign_order_to_rider_impl(o.id,v_rider_id,p_offer_timeout_seconds);
END;
$function$;

CREATE OR REPLACE FUNCTION public.dispatch_waiting_deliveries_impl(
  p_restaurant_id text,
  p_limit integer DEFAULT 25
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE rec record; n int:=0; result jsonb:='[]'::jsonb; x jsonb; v_branch_id uuid;
BEGIN
  -- Resolve the caller's branch from their active staff or rider session.
  SELECT s.branch_id INTO v_branch_id
  FROM public.staff_access sa
  JOIN public.sessions s ON s.id=sa.session_id
  WHERE sa.user_id=auth.uid()
    AND s.restaurant_id=btrim(p_restaurant_id)
    AND s.is_active=true
    AND s.branch_id IS NOT NULL
  ORDER BY sa.last_seen_at DESC
  LIMIT 1;

  IF v_branch_id IS NULL THEN
    SELECT r.branch_id INTO v_branch_id
    FROM public.rider_portal_sessions ps
    JOIN public.riders r ON r.id=ps.rider_id
    WHERE ps.auth_user_id=auth.uid()
      AND ps.restaurant_id=btrim(p_restaurant_id)
      AND ps.revoked_at IS NULL
      AND ps.last_seen_at>now()-interval '30 days'
      AND r.is_active=true
      AND r.branch_id IS NOT NULL
    ORDER BY ps.last_seen_at DESC
    LIMIT 1;
  END IF;

  IF v_branch_id IS NULL THEN
    SELECT s.branch_id INTO v_branch_id
    FROM public.rider_access ra
    JOIN public.sessions s ON s.id=ra.session_id
    WHERE ra.user_id=auth.uid()
      AND s.restaurant_id=btrim(p_restaurant_id)
      AND s.is_active=true
      AND s.branch_id IS NOT NULL
    ORDER BY s.created_at DESC
    LIMIT 1;
  END IF;

  IF v_branch_id IS NULL THEN
    RETURN jsonb_build_object('ok',false,'reason','branch_not_selected','processed',0,'results','[]'::jsonb);
  END IF;

  FOR rec IN
    SELECT o.id
    FROM public.orders o
    JOIN public.sessions s ON s.id=o.session_id
    WHERE s.restaurant_id=btrim(p_restaurant_id)
      AND s.branch_id=v_branch_id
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

  RETURN jsonb_build_object('ok',true,'branch_id',v_branch_id,'processed',n,'results',result);
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_portal_list_orders(p_portal_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE ps public.rider_portal_sessions%ROWTYPE; v_branch_id uuid; thash text:=encode(extensions.digest(btrim(p_portal_token),'sha256'),'hex'); rows jsonb;
BEGIN
  SELECT * INTO ps FROM public.rider_portal_sessions
  WHERE token_hash=thash AND auth_user_id=auth.uid()
    AND revoked_at IS NULL AND last_seen_at>now()-interval '30 days';
  IF NOT FOUND THEN RAISE EXCEPTION 'RIDER_SESSION_EXPIRED'; END IF;

  SELECT r.branch_id INTO v_branch_id FROM public.riders r
  WHERE r.id=ps.rider_id AND r.restaurant_id=ps.restaurant_id AND r.is_active=true;

  IF v_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=v_branch_id AND b.restaurant_id=ps.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'BRANCH_ASSIGNMENT_REQUIRED';
  END IF;

  UPDATE public.rider_portal_sessions SET last_seen_at=now() WHERE id=ps.id;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id',o.id,'session_id',o.session_id,'status',o.status,'fulfillment',o.fulfillment,
    'items',o.items,'total',o.total,'customer_name',o.customer_name,'customer_phone',o.customer_phone,
    'customer_address',o.customer_address,'customer_lat',o.customer_lat,'customer_lng',o.customer_lng,
    'area_name',o.area_name,'assignment_status',o.assignment_status,'assigned_at',o.assigned_at,
    'created_at',o.created_at,'branch_name',coalesce(b.branch_name,'Main Branch')
  ) ORDER BY o.created_at DESC),'[]'::jsonb)
  INTO rows
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  LEFT JOIN public.restaurant_branches b ON b.id=s.branch_id
  WHERE o.assigned_rider_id=ps.rider_id
    AND s.restaurant_id=ps.restaurant_id
    AND s.branch_id=v_branch_id
    AND o.fulfillment='delivery'
    AND o.status IN ('pending','cooking');

  RETURN rows;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rider_register_with_invite(
  p_invite_token text,
  p_full_name text,
  p_phone text,
  p_pin text,
  p_photo_url text DEFAULT NULL,
  p_email text DEFAULT NULL,
  p_whatsapp text DEFAULT NULL,
  p_primary_area text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
DECLARE v_inv public.rider_invitations%ROWTYPE; v_row public.riders%ROWTYPE;
  v_branch_id uuid; v_area text:=nullif(btrim(coalesce(p_primary_area,'')),'');
  v_uid uuid:=auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTHENTICATION_REQUIRED'; END IF;

  SELECT * INTO v_inv FROM public.rider_invitations
  WHERE invite_token=btrim(p_invite_token)
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_INVITE'; END IF;
  IF v_inv.is_revoked OR v_inv.used_at IS NOT NULL OR v_inv.expires_at<now() THEN
    RAISE EXCEPTION 'INVITE_INVALID_OR_EXPIRED';
  END IF;

  SELECT s.branch_id INTO v_branch_id
  FROM public.sessions s
  WHERE s.id=v_inv.created_by_session_id
    AND s.restaurant_id=v_inv.restaurant_id;
  IF v_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.restaurant_branches b
    WHERE b.id=v_branch_id AND b.restaurant_id=v_inv.restaurant_id AND b.is_active=true
  ) THEN
    RAISE EXCEPTION 'INVITE_BRANCH_NOT_ACTIVE';
  END IF;

  IF nullif(btrim(coalesce(p_full_name,'')),'') IS NULL
     OR nullif(btrim(coalesce(p_phone,'')),'') IS NULL
     OR length(btrim(coalesce(p_pin,'')))<4 THEN
    RAISE EXCEPTION 'NAME_PHONE_AND_PIN_REQUIRED';
  END IF;

  IF v_area IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.delivery_areas da
    JOIN public.sessions ds ON ds.id=da.session_id
    WHERE ds.restaurant_id=v_inv.restaurant_id
      AND ds.branch_id=v_branch_id
      AND ds.is_active=true
      AND lower(btrim(da.name))=lower(v_area)
  ) THEN
    RAISE EXCEPTION 'AREA_NOT_CONFIGURED_FOR_BRANCH';
  END IF;

  INSERT INTO public.riders(
    restaurant_id,branch_id,full_name,phone,email,whatsapp,photo_url,
    pin_hash,duty_status,primary_area,auth_user_id
  )
  VALUES(
    v_inv.restaurant_id,v_branch_id,btrim(p_full_name),btrim(p_phone),
    nullif(btrim(coalesce(p_email,'')),''),
    nullif(btrim(coalesce(p_whatsapp,'')),''),
    nullif(btrim(coalesce(p_photo_url,'')),''),
    extensions.crypt(btrim(p_pin),extensions.gen_salt('bf',8)),
    'OFF_DUTY',v_area,v_uid
  )
  RETURNING * INTO v_row;

  IF v_area IS NOT NULL THEN
    INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    VALUES(v_row.id,v_inv.restaurant_id,v_branch_id,v_area);
  END IF;

  UPDATE public.rider_invitations SET used_at=now(),used_by_rider_id=v_row.id WHERE id=v_inv.id;

  RETURN jsonb_build_object('ok',true,'rider_id',v_row.id,'restaurant_id',v_row.restaurant_id,'branch_id',v_branch_id,'full_name',v_row.full_name);
END;
$function$;

-- New RPCs are intentionally only executable by signed-in users and service_role.
REVOKE ALL ON FUNCTION public.staff_list_branch_rider_areas(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_list_branch_rider_areas(uuid,text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.staff_assign_existing_rider(uuid,text,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_assign_existing_rider(uuid,text,uuid,text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.staff_set_rider_primary_area(uuid,text,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_set_rider_primary_area(uuid,text,uuid,text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.pick_fair_rider_for_branch(text,uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pick_fair_rider_for_branch(text,uuid,text) TO service_role;
