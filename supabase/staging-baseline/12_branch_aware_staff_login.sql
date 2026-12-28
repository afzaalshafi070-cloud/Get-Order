-- Staging-only branch-aware counter login and session resume. Do not run in production.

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
    order by created_at desc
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

  IF NOT FOUND AND v_branch_id IS NOT NULL THEN
    -- A branch's first shift is seeded only from the explicit default branch.
    SELECT id INTO v_default_branch_id
    FROM public.restaurant_branches
    WHERE restaurant_id=v_restaurant_id AND is_active=true AND is_default=true
    LIMIT 1;
    IF v_default_branch_id IS NOT NULL AND v_default_branch_id<>v_branch_id THEN
      SELECT * INTO v_old FROM public.sessions
      WHERE restaurant_id=v_restaurant_id AND branch_id=v_default_branch_id
      ORDER BY created_at DESC LIMIT 1;
    END IF;
  END IF;

  IF FOUND THEN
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

CREATE OR REPLACE FUNCTION public._staff_login_unratelimited(p_restaurant_name text, p_pin text, p_activation_code text DEFAULT ''::text, p_tab_secret text DEFAULT ''::text, p_silent boolean DEFAULT false, p_device_token text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
BEGIN
  RETURN public._staff_login_branch_unratelimited(
    p_restaurant_name,p_pin,p_activation_code,p_tab_secret,p_silent,p_device_token,NULL
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.staff_login_branch(p_restaurant_name text, p_pin text, p_activation_code text, p_tab_secret text, p_silent boolean, p_device_token text, p_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_ip text := public.rate_limit_client_ip();
  v_uid_bucket text;
  v_ip_bucket text;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if length(v_slug) < 2 or length(v_slug) > 80 then
    raise exception 'INVALID_RESTAURANT';
  end if;

  v_uid_bucket := 'staff-pin:uid:' || encode(digest(v_slug || ':' || v_uid::text, 'sha256'), 'hex');
  v_ip_bucket := case
    when v_ip is null or v_ip = 'unknown' then null
    else 'staff-pin:ip:' || encode(digest(v_slug || ':' || v_ip, 'sha256'), 'hex')
  end;

  if public.rate_limit_blocked(v_uid_bucket)
     or (v_ip_bucket is not null and public.rate_limit_blocked(v_ip_bucket)) then
    raise exception 'STAFF_LOGIN_TEMPORARILY_BLOCKED';
  end if;

  begin
    v_result := public._staff_login_branch_unratelimited(
      p_restaurant_name, p_pin, p_activation_code, p_tab_secret, p_silent, p_device_token, p_branch_id
    );
  exception when others then
    if sqlerrm = 'INVALID_PIN' then
      -- Per-user: 5 failures / 15 minutes.
      perform public.rate_limit_record_failure(v_uid_bucket, 5, 900, 900);
      -- Per restaurant + IP: 30 failures / 15 minutes.
      -- The restaurant slug is included so one venue cannot block another.
      if v_ip_bucket is not null then
        perform public.rate_limit_record_failure(v_ip_bucket, 30, 900, 900);
      end if;
    end if;
    raise;
  end;

  -- Clear only the successful user's bucket. Do not clear the shared IP bucket.
  delete from public.rate_limit_counters where bucket_key = v_uid_bucket;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.staff_resume(p_tab_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_access staff_access%rowtype;
  v_session sessions%rowtype;
  v_plan jsonb;
begin
  if v_uid is null or length(trim(coalesce(p_tab_secret,'')))<16 then return jsonb_build_object('ok',false); end if;
  select * into v_access from staff_access where user_id=v_uid and tab_secret=p_tab_secret limit 1;
  if not found then return jsonb_build_object('ok',false); end if;
  select * into v_session from sessions where id=v_access.session_id and is_active=true;
  if not found then delete from staff_access where id=v_access.id; return jsonb_build_object('ok',false); end if;
  if v_session.branch_id is null or not exists (
    select 1 from public.restaurant_branches b
    where b.id=v_session.branch_id and b.restaurant_id=v_session.restaurant_id and b.is_active=true
  ) then
    return jsonb_build_object('ok',false,'code','BRANCH_NOT_ACTIVE');
  end if;
  update staff_access set last_seen_at=now() where id=v_access.id;
  update sessions set last_seen_at=now() where id=v_session.id;
  v_plan := ensure_restaurant_plan_access(v_session.restaurant_id,v_session.restaurant_name);
  select * into v_session from sessions where id=v_session.id;
  return jsonb_build_object('ok',true,'session',to_jsonb(v_session)-'pin_hash','plan',v_plan,'payment_accounts',coalesce(list_active_payment_accounts(),'[]'::jsonb));
end;
$function$;

REVOKE ALL ON FUNCTION public._staff_login_branch_unratelimited(text,text,text,text,boolean,text,uuid) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public._staff_login_branch_unratelimited(text,text,text,text,boolean,text,uuid) TO service_role;

REVOKE ALL ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) FROM PUBLIC,anon;

GRANT EXECUTE ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) TO authenticated,service_role;
