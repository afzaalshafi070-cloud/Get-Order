-- Get Order: Foodpanda-style independent outlet sessions, configuration, riders and dispatch.

-- Apply only after reviewing the production rider backfill preflight. This migration fails closed

-- if an active historical rider cannot be mapped to exactly one branch.

-- Staging-only multi-branch ownership foundation.
-- Apply only to isolated staging project tycwwuzagdrfuidhbrqg.
-- No production rows or application sessions are copied or modified.
-- Nullable branch_id columns preserve compatibility while old RPCs are being migrated.
ALTER TABLE public.riders
  ADD COLUMN IF NOT EXISTS branch_id uuid;

ALTER TABLE public.rider_area_assignments
  ADD COLUMN IF NOT EXISTS branch_id uuid;

-- Backfill historical rider ownership only where all historical assignments identify one branch.
-- Ambiguous legacy profiles stay unassigned and are never guessed into an outlet.
WITH rider_branch_history AS (
  SELECT o.assigned_rider_id AS rider_id,
         min(s.branch_id::text)::uuid AS branch_id,
         count(DISTINCT s.branch_id) AS branch_count
  FROM public.orders o
  JOIN public.sessions s ON s.id=o.session_id
  WHERE o.assigned_rider_id IS NOT NULL AND s.branch_id IS NOT NULL
  GROUP BY o.assigned_rider_id
)
UPDATE public.riders r
SET branch_id=h.branch_id, updated_at=now()
FROM rider_branch_history h
WHERE h.rider_id=r.id AND h.branch_count=1 AND r.branch_id IS NULL;

DO $branch$
BEGIN
  IF EXISTS (SELECT 1 FROM public.riders WHERE is_active=true AND branch_id IS NULL) THEN
    RAISE EXCEPTION 'ACTIVE_RIDERS_REQUIRE_MANUAL_BRANCH_ASSIGNMENT';
  END IF;
END
$branch$;

UPDATE public.rider_area_assignments a
SET branch_id=r.branch_id
FROM public.riders r
WHERE r.id=a.rider_id AND a.restaurant_id=r.restaurant_id
  AND a.branch_id IS NULL AND r.branch_id IS NOT NULL;


-- A composite key is needed so a branch FK can prove that the branch belongs
-- to the same restaurant recorded by the child row.
DO $branch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.restaurant_branches'::regclass
      AND conname='restaurant_branches_id_restaurant_key'
  ) THEN
    ALTER TABLE public.restaurant_branches
      ADD CONSTRAINT restaurant_branches_id_restaurant_key
      UNIQUE (id, restaurant_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.riders'::regclass
      AND conname='riders_id_restaurant_branch_key'
  ) THEN
    ALTER TABLE public.riders
      ADD CONSTRAINT riders_id_restaurant_branch_key
      UNIQUE (id, restaurant_id, branch_id);
  END IF;
END
$branch$;

DO $branch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.sessions'::regclass
      AND conname='sessions_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.sessions
      ADD CONSTRAINT sessions_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.branch_delivery_areas'::regclass
      AND conname='branch_delivery_areas_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.branch_delivery_areas
      ADD CONSTRAINT branch_delivery_areas_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.riders'::regclass
      AND conname='riders_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.riders
      ADD CONSTRAINT riders_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.rider_area_assignments'::regclass
      AND conname='rider_area_assignments_branch_restaurant_fkey'
  ) THEN
    ALTER TABLE public.rider_area_assignments
      ADD CONSTRAINT rider_area_assignments_branch_restaurant_fkey
      FOREIGN KEY (branch_id, restaurant_id)
      REFERENCES public.restaurant_branches (id, restaurant_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.rider_area_assignments'::regclass
      AND conname='rider_area_assignments_rider_branch_fkey'
  ) THEN
    ALTER TABLE public.rider_area_assignments
      ADD CONSTRAINT rider_area_assignments_rider_branch_fkey
      FOREIGN KEY (rider_id, restaurant_id, branch_id)
      REFERENCES public.riders (id, restaurant_id, branch_id)
      NOT VALID;
  END IF;
END
$branch$;

ALTER TABLE public.sessions
  VALIDATE CONSTRAINT sessions_branch_restaurant_fkey;
ALTER TABLE public.branch_delivery_areas
  VALIDATE CONSTRAINT branch_delivery_areas_branch_restaurant_fkey;
ALTER TABLE public.riders
  VALIDATE CONSTRAINT riders_branch_restaurant_fkey;
ALTER TABLE public.rider_area_assignments
  VALIDATE CONSTRAINT rider_area_assignments_branch_restaurant_fkey;
ALTER TABLE public.rider_area_assignments
  VALIDATE CONSTRAINT rider_area_assignments_rider_branch_fkey;

CREATE INDEX IF NOT EXISTS idx_sessions_branch_restaurant
  ON public.sessions (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_branch_delivery_areas_branch_restaurant
  ON public.branch_delivery_areas (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_riders_branch_restaurant
  ON public.riders (branch_id, restaurant_id);
CREATE INDEX IF NOT EXISTS idx_rider_area_assignments_branch_restaurant
  ON public.rider_area_assignments (branch_id, restaurant_id);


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



-- Branch-aware staff login compatibility for the existing restaurant_plans schema.
-- restaurant_plans has updated_at and activated_at, but no created_at column.

CREATE OR REPLACE FUNCTION public._staff_login_branch_unratelimited(p_restaurant_name text, p_pin text, p_activation_code text, p_tab_secret text, p_silent boolean, p_device_token text, p_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_restaurant_id text;
  v_branch_id uuid := p_branch_id;
  v_default_branch_id uuid;
  v_branch_count integer := 0;
  v_branches jsonb;
  v_has_old boolean := false;
  v_active sessions%rowtype;
  v_old sessions%rowtype;
  v_new sessions%rowtype;
  v_access staff_access%rowtype;
  v_code activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
  v_plan_json jsonb;
  v_pay jsonb;
  v_now timestamptz := now();
  v_device_hash text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                             then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(coalesce(p_pin, ''))) > 32 then raise exception 'INVALID_PIN'; end if;
  if length(v_slug) < 2 or length(v_slug) > 80 then raise exception 'INVALID_RESTAURANT'; end if;
  if length(trim(coalesce(p_tab_secret, ''))) < 16 then raise exception 'Tab session missing'; end if;

  -- 1) Plan lookup: exact id first, then normalised name.
  select * into v_plan from restaurant_plans where restaurant_id = v_slug;
  if not found then
    select * into v_plan from restaurant_plans
    where btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-') = v_slug
    order by updated_at desc, activated_at desc
    limit 1;
  end if;
  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;
  v_restaurant_id := v_plan.restaurant_id;

  v_plan_json := ensure_restaurant_plan_access(v_restaurant_id, p_restaurant_name);
  select * into v_plan from restaurant_plans where restaurant_id = v_restaurant_id;
  v_pay := list_active_payment_accounts();

  -- 1b) Self-registered restaurant on a NEW device: recovery code is required.
  if v_plan.registered_via = 'self' and v_plan.activation_required = false
     and (v_device_hash is null or v_plan.device_hash is distinct from v_device_hash) then
    if v_plan.recovery_hash is null
       or encode(digest(upper(trim(coalesce(p_activation_code, ''))), 'sha256'), 'hex') <> v_plan.recovery_hash then
      raise exception 'NEW_DEVICE_RECOVERY_CODE_REQUIRED';
    end if;
  end if;

  -- Resolve/verify branch only after valid PIN and any required new-device Recovery Code.
  SELECT count(*) INTO v_branch_count
  FROM public.restaurant_branches
  WHERE restaurant_id=v_restaurant_id AND is_active=true;

  IF v_branch_count=0 AND EXISTS (
    SELECT 1 FROM public.sessions WHERE restaurant_id=v_restaurant_id
  ) THEN
    -- Verify the legacy PIN before making any branch/backfill change.
    IF NOT EXISTS (
      SELECT 1 FROM public.sessions s
      WHERE s.restaurant_id=v_restaurant_id AND s.pin_hash IS NOT NULL
        AND extensions.crypt(p_pin,s.pin_hash)=s.pin_hash
    ) THEN
      RAISE EXCEPTION 'INVALID_PIN';
    END IF;
    -- Legacy restaurant with shifts but no branch rows: create one deterministic branch.
    INSERT INTO public.restaurant_branches(restaurant_id,branch_name,is_active,is_default)
    VALUES(v_restaurant_id,'Main Branch',true,true)
    ON CONFLICT DO NOTHING;
    SELECT id INTO v_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true
    ORDER BY is_default DESC,created_at,id LIMIT 1;
    IF v_branch_id IS NULL THEN RAISE EXCEPTION 'NO_ACTIVE_BRANCH'; END IF;
    UPDATE public.sessions SET branch_id=v_branch_id
    WHERE restaurant_id=v_restaurant_id AND branch_id IS NULL;
    v_branch_count:=1;
  END IF;

  IF p_branch_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.restaurant_branches b
      WHERE b.id=p_branch_id AND b.restaurant_id=v_restaurant_id AND b.is_active=true
    ) THEN
      RAISE EXCEPTION 'INVALID_PIN';
    END IF;
    v_branch_id:=p_branch_id;
  ELSIF v_branch_count=1 THEN
    SELECT id INTO v_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true
    ORDER BY is_default DESC,created_at,id LIMIT 1;
  ELSIF v_branch_count>1 THEN
    IF p_silent THEN RETURN jsonb_build_object('ok',false,'code','SILENT_RESUME_FAILED'); END IF;

    -- Branch names/IDs are released only after a valid restaurant PIN.
    IF NOT EXISTS (
      SELECT 1 FROM public.sessions s
      WHERE s.restaurant_id=v_restaurant_id AND s.pin_hash IS NOT NULL
        AND extensions.crypt(p_pin,s.pin_hash)=s.pin_hash
    ) AND (
      v_plan.initial_pin_hash IS NULL
      OR extensions.crypt(p_pin,v_plan.initial_pin_hash) IS DISTINCT FROM v_plan.initial_pin_hash
    ) THEN
      RAISE EXCEPTION 'INVALID_PIN';
    END IF;

    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'id',b.id,'branch_name',b.branch_name,'is_default',b.is_default
    ) ORDER BY b.is_default DESC,b.created_at,b.branch_name),'[]'::jsonb)
    INTO v_branches
    FROM public.restaurant_branches b
    WHERE b.restaurant_id=v_restaurant_id AND b.is_active=true;

    RETURN jsonb_build_object('ok',true,'branch_selection_required',true,'branches',v_branches);
  END IF;

  IF v_branch_id IS NULL AND v_branch_count>0 THEN RAISE EXCEPTION 'INVALID_PIN'; END IF;

  IF v_branch_id IS NOT NULL AND v_branch_count=1
     AND EXISTS (SELECT 1 FROM public.sessions WHERE restaurant_id=v_restaurant_id AND branch_id IS NULL) THEN
    -- A wrong PIN must not backfill legacy sessions merely by calling login.
    IF NOT EXISTS (
      SELECT 1 FROM public.sessions s
      WHERE s.restaurant_id=v_restaurant_id AND s.branch_id IS NULL
        AND s.pin_hash IS NOT NULL AND extensions.crypt(p_pin,s.pin_hash)=s.pin_hash
    ) THEN
      RAISE EXCEPTION 'INVALID_PIN';
    END IF;
    UPDATE public.sessions SET branch_id=v_branch_id
    WHERE restaurant_id=v_restaurant_id AND branch_id IS NULL;
  END IF;

  -- 2) A session is already live for this selected branch: PIN + resume or takeover rule.
  select * into v_active from sessions
  where restaurant_id = v_restaurant_id and branch_id = v_branch_id and is_active = true
  order by created_at desc limit 1 for update;
  if found then
    if v_active.pin_hash is null or crypt(p_pin, v_active.pin_hash) <> v_active.pin_hash then raise exception 'INVALID_PIN'; end if;
    select * into v_access from staff_access where session_id = v_active.id;
    if found and v_access.user_id = v_uid and v_access.tab_secret = p_tab_secret then
      update staff_access set last_seen_at = v_now where session_id = v_active.id;
      update sessions set last_seen_at = v_now where id = v_active.id;
      if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
      return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
    end if;
    if p_silent then return jsonb_build_object('ok', false, 'code', 'SILENT_RESUME_FAILED'); end if;
    if found and v_access.last_seen_at > v_now - interval '45 seconds' then raise exception 'RESTAURANT_ALREADY_ACTIVE'; end if;
    update staff_access set user_id = v_uid, tab_secret = p_tab_secret, last_seen_at = v_now where session_id = v_active.id;
    if not found then insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_active.id, v_uid, p_tab_secret, v_now); end if;
    update sessions set last_seen_at = v_now where id = v_active.id;
    select * into v_active from sessions where id = v_active.id;
    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 3) Earlier shift existed: new shift with the same PIN (no code needed).
  select * into v_old from sessions
  where restaurant_id = v_restaurant_id and branch_id = v_branch_id
  order by created_at desc limit 1;
  v_has_old := FOUND;

  IF NOT v_has_old AND v_branch_id IS NOT NULL THEN
    -- A branch's first shift is seeded only from the explicit active default branch.
    SELECT id INTO v_default_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true AND is_default=true
    LIMIT 1;
    IF v_default_branch_id IS NOT NULL AND v_default_branch_id<>v_branch_id THEN
      SELECT * INTO v_old FROM public.sessions
      WHERE restaurant_id=v_restaurant_id AND branch_id=v_default_branch_id
      ORDER BY created_at DESC LIMIT 1;
      v_has_old := FOUND;
    END IF;
  END IF;

  IF NOT v_has_old AND EXISTS (
    SELECT 1 FROM public.sessions WHERE restaurant_id=v_restaurant_id
  ) THEN
    RAISE EXCEPTION 'BRANCH_NOT_INITIALIZED';
  END IF;

  IF NOT v_has_old AND v_branch_count>1 THEN
    SELECT id INTO v_default_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true AND is_default=true
    LIMIT 1;
    IF v_branch_id IS DISTINCT FROM v_default_branch_id THEN
      RAISE EXCEPTION 'DEFAULT_BRANCH_FIRST_REQUIRED';
    END IF;
  END IF;

  IF v_has_old THEN
    if v_old.pin_hash is null or crypt(p_pin, v_old.pin_hash) <> v_old.pin_hash then raise exception 'INVALID_PIN'; end if;
    insert into sessions(
      restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
      shift_started_at, last_seen_at, logo_url, theme, tax_percent, tax_label, branch_id
    ) values(
      v_restaurant_id, v_plan.restaurant_name, v_old.pin_hash,
      coalesce(nullif(trim(v_old.qr_secret), ''), encode(gen_random_bytes(16), 'hex')),
      coalesce(nullif(trim(v_old.rider_secret), ''), encode(gen_random_bytes(24), 'hex')),
      true, v_now, v_now, v_old.logo_url, coalesce(v_old.theme, '{}'::jsonb),
      coalesce(v_old.tax_percent, 0), coalesce(nullif(v_old.tax_label, ''), 'Tax'), v_branch_id
    ) returning * into v_new;

    insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

    -- Copy menu_items using the real schema columns (photo_url, badge, stock_quantity, translations).
    insert into menu_items(session_id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, translations)
      select v_new.id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, coalesce(translations, '{}'::jsonb)
      from menu_items where session_id = v_old.id;

    insert into delivery_areas(session_id, name, charge)
      select v_new.id, name, charge from delivery_areas where session_id = v_old.id;

    insert into deals(session_id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order)
      select v_new.id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order
      from deals where session_id = v_old.id;

    -- Carry over Costing & Inventory (raw_materials, overheads, recipes) across shifts.
      insert into raw_materials(session_id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes)
        select v_new.id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes
        from raw_materials where session_id = v_old.id
        on conflict do nothing;

      insert into overheads(session_id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active)
        select v_new.id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active
        from overheads where session_id = v_old.id;

      insert into recipes(menu_item_id, raw_material_id, quantity)
        select m_new.id, rm_new.id, r.quantity
        from recipes r
        join menu_items m_old on m_old.id = r.menu_item_id and m_old.session_id = v_old.id
        join menu_items m_new on m_new.session_id = v_new.id and m_new.category = m_old.category and m_new.name = m_old.name
        join raw_materials rm_old on rm_old.id = r.raw_material_id and rm_old.session_id = v_old.id
        join raw_materials rm_new on rm_new.session_id = v_new.id and lower(rm_new.name) = lower(rm_old.name)
        on conflict do nothing;


    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_shift', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 4) First ever login: activation code required.
  if length(trim(coalesce(p_activation_code, ''))) < 4 then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  select * into v_code from activation_codes
  where upper(trim(code)) = upper(trim(p_activation_code))
    and is_used = false
    and coalesce(is_revoked, false) = false
    and (restaurant_id is null or restaurant_id = v_restaurant_id)
  for update;
  if not found then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  if v_plan.initial_pin_hash is null or crypt(p_pin, v_plan.initial_pin_hash) <> v_plan.initial_pin_hash then raise exception 'INVALID_PIN'; end if;

  IF v_branch_id IS NULL THEN
    INSERT INTO public.restaurant_branches(restaurant_id,branch_name,is_active,is_default)
    VALUES(v_restaurant_id,'Main Branch',true,true)
    ON CONFLICT DO NOTHING;
    SELECT id INTO v_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true
    ORDER BY is_default DESC,created_at,id LIMIT 1;
  END IF;
  IF v_branch_id IS NULL THEN RAISE EXCEPTION 'NO_ACTIVE_BRANCH'; END IF;

  insert into sessions(
    restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
    shift_started_at, last_seen_at, tax_percent, tax_label, branch_id
  ) values(
    v_restaurant_id, v_plan.restaurant_name, v_plan.initial_pin_hash,
    encode(gen_random_bytes(16), 'hex'), encode(gen_random_bytes(24), 'hex'),
    true, v_now, v_now, 0, 'Tax', v_branch_id
  ) returning * into v_new;

  update activation_codes set is_used = true, used_by = v_restaurant_id, used_at = v_now where id = v_code.id;

  update restaurant_plans
  set activation_required = false, initial_pin_hash = null, device_hash = coalesce(v_device_hash, device_hash), updated_at = v_now
  where restaurant_id = v_restaurant_id;

  insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

  return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_restaurant', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
exception when unique_violation then
  raise exception 'RESTAURANT_ALREADY_ACTIVE';
end;
$function$;


REVOKE ALL ON FUNCTION public._staff_login_branch_unratelimited(text,text,text,text,boolean,text,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._staff_login_branch_unratelimited(text,text,text,text,boolean,text,uuid) TO service_role;


-- Staging-only: make branch-login PIN failures durable so throttling works.
-- Return a structured error for INVALID_PIN instead of rethrowing it. A rethrow
-- aborts the RPC transaction and rolls the counter write back.

CREATE OR REPLACE FUNCTION public.staff_login_branch(
  p_restaurant_name text,
  p_pin text,
  p_activation_code text,
  p_tab_secret text,
  p_silent boolean,
  p_device_token text,
  p_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_ip text := public.rate_limit_client_ip();
  v_uid_bucket text;
  v_ip_bucket text;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF length(v_slug) < 2 OR length(v_slug) > 80 THEN
    RAISE EXCEPTION 'INVALID_RESTAURANT';
  END IF;

  v_uid_bucket := 'staff-pin:uid:' || encode(digest(v_slug || ':' || v_uid::text, 'sha256'), 'hex');
  v_ip_bucket := CASE
    WHEN v_ip IS NULL OR v_ip = 'unknown' THEN NULL
    ELSE 'staff-pin:ip:' || encode(digest(v_slug || ':' || v_ip, 'sha256'), 'hex')
  END;

  IF public.rate_limit_blocked(v_uid_bucket)
     OR (v_ip_bucket IS NOT NULL AND public.rate_limit_blocked(v_ip_bucket)) THEN
    RAISE EXCEPTION 'STAFF_LOGIN_TEMPORARILY_BLOCKED';
  END IF;

  BEGIN
    v_result := public._staff_login_branch_unratelimited(
      p_restaurant_name, p_pin, p_activation_code, p_tab_secret, p_silent, p_device_token, p_branch_id
    );
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'INVALID_PIN' THEN
      -- A rethrown exception aborts this RPC and rolls the counter write back.
      PERFORM public.rate_limit_record_failure(v_uid_bucket, 5, 900, 900);
      IF v_ip_bucket IS NOT NULL THEN
        PERFORM public.rate_limit_record_failure(v_ip_bucket, 30, 900, 900);
      END IF;
      RETURN jsonb_build_object('ok', false, 'code', 'INVALID_PIN');
    END IF;
    RAISE;
  END;

  DELETE FROM public.rate_limit_counters WHERE bucket_key = v_uid_bucket;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) TO authenticated, service_role;
