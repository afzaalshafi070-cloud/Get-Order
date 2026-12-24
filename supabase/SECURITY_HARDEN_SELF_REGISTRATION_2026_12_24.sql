-- Get Order: harden self-service restaurant registration.
-- Applied to production Supabase on 2026-12-24.
-- Adds a gateway-IP registration throttle alongside existing phone/device limits.
-- Aligns the function fallback with the configured 30-day trial.
-- No frontend or customer portal UI changes.

CREATE OR REPLACE FUNCTION public.self_register_restaurant(
  p_name text,
  p_pin text,
  p_phone text,
  p_plan text DEFAULT 'trial'::text,
  p_city text DEFAULT NULL::text,
  p_device_token text DEFAULT ''::text,
  p_plan_tier text DEFAULT 'growth'::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_id text := btrim(lower(regexp_replace(trim(coalesce(p_name, '')), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_phone text := normalize_phone(p_phone);
  v_kind text := case when p_plan = 'paid' then 'paid' else 'trial' end;
  v_tier text := case when lower(coalesce(p_plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(p_plan_tier) else 'growth' end;
  v_now timestamptz := now();
  v_trial_days int := 30;
  v_code text;
  v_recovery text;
  v_device text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                        then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
  v_device_count int;
  v_phone_rate_key text := encode(digest('phone:' || v_phone, 'sha256'), 'hex');
  v_device_rate_key text;
  v_ip text;
  v_ip_rate_key text;
begin
  if length(v_name) < 2 or length(v_name) > 80 or length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(p_pin)) > 6 then raise exception 'INVALID_PIN'; end if;
  if length(v_phone) < 10 or length(v_phone) > 15 then raise exception 'INVALID_PHONE'; end if;

  -- Rate-limit by phone, stable device token, and gateway-provided client IP.
  if not public._consume_registration_rate_limit(v_phone_rate_key, 5, interval '1 hour') then
    return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
  end if;

  if v_device is not null then
    v_device_rate_key := encode(digest('device:' || v_device, 'sha256'), 'hex');
    if not public._consume_registration_rate_limit(v_device_rate_key, 10, interval '15 minutes') then
      return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
    end if;
  end if;

  v_ip := public.rate_limit_client_ip();
  if v_ip is not null and v_ip <> 'unknown' then
    v_ip_rate_key := encode(digest('registration-ip:' || v_ip, 'sha256'), 'hex');
    if not public._consume_registration_rate_limit(v_ip_rate_key, 20, interval '1 hour') then
      return jsonb_build_object('ok', false, 'code', 'REGISTRATION_RATE_LIMITED');
    end if;
  end if;

  if exists(select 1 from restaurant_plans where restaurant_id = v_id) then raise exception 'RESTAURANT_EXISTS'; end if;
  if exists(select 1 from restaurant_plans where normalize_phone(contact_phone) = v_phone) then raise exception 'PHONE_ALREADY_REGISTERED'; end if;
  if exists(
    select 1 from restaurant_plans
    where extensions.similarity(btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-'), v_id) >= 0.6
  ) then raise exception 'NAME_TOO_SIMILAR'; end if;
  if v_device is not null then
    select count(*) into v_device_count from restaurant_plans where device_hash = v_device;
    if v_device_count >= 2 then raise exception 'DEVICE_LIMIT'; end if;
  end if;

  select greatest(coalesce(nullif(value, '')::int, 30), 1)
  into v_trial_days from app_settings where key = 'default_trial_days';

  v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 8));
  v_recovery := 'RC-' || upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 12));

  insert into restaurant_plans(
    restaurant_id, restaurant_name, plan_status, plan_tier, trial_ends_at, billing_cycle, activated_at,
    activation_required, initial_pin_hash, contact_phone, city, registered_via, recovery_hash,
    device_hash, notes
  ) values(
    v_id, v_name, 'trial', v_tier, v_now + make_interval(days => coalesce(v_trial_days, 30)), 'month', v_now,
    true, crypt(trim(p_pin), gen_salt('bf', 10)), trim(p_phone), nullif(trim(coalesce(p_city, '')), ''),
    'self', encode(digest(v_recovery, 'sha256'), 'hex'), v_device,
    case when v_kind = 'paid' then 'Paid tier selected (' || v_tier || '): complete payment via Subscription screen' end
  );

  insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
  values(v_code, false, false, v_id, v_now);

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('self_register', v_id, 'success', jsonb_build_object('plan', v_kind, 'plan_tier', v_tier, 'phone_last4', right(v_phone, 4)));

  delete from public.registration_rate_limits where updated_at < now() - interval '2 days';

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'restaurant_name', v_name,
    'plan', v_kind,
    'plan_tier', v_tier,
    'activation_code', v_code,
    'recovery_code', v_recovery
  );
exception when unique_violation then
  raise exception 'RESTAURANT_EXISTS';
end;
$function$;
