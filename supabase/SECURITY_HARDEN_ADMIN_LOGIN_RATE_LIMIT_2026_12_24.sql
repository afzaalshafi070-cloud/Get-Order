-- Applied to live Supabase on 2026-12-24.
-- Purpose: prevent a single anonymous/authenticated client from globally locking
-- all admin users out by submitting 15 incorrect admin keys.
--
-- admin_verify_key now applies independent 10-failure / 10-minute limits per
-- authenticated user and per request IP (when available). A successful login
-- clears only those two buckets.
--
-- _admin_assert continues to validate the configured admin key for every
-- privileged admin RPC, but no longer trusts a shared global failed-attempt
-- counter that any client could exhaust.
--
-- Public/anon execution remains revoked for both internal assertion and
-- admin login verification. Authenticated users can call admin_verify_key
-- after anonymous Supabase sign-in, matching the existing AdminPanel flow.

create or replace function public.admin_verify_key(p_admin_key text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $function$
declare
  v text;
  v_uid uuid := auth.uid();
  v_ip text := public.rate_limit_client_ip();
  v_uid_key text;
  v_ip_key text;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'AUTHENTICATION_REQUIRED');
  end if;

  v_uid_key := 'admin-login:uid:' || v_uid::text;
  v_ip_key := case when v_ip is null or v_ip = 'unknown'
                   then null
                   else 'admin-login:ip:' || v_ip end;

  if public.rate_limit_blocked(v_uid_key)
     or (v_ip_key is not null and public.rate_limit_blocked(v_ip_key)) then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_RATE_LIMIT');
  end if;

  select value into v from public.app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_NOT_CONFIGURED');
  end if;

  if trim(coalesce(p_admin_key, '')) <> trim(v) then
    perform public.rate_limit_record_failure(v_uid_key, 10, 600, 600);
    if v_ip_key is not null then
      perform public.rate_limit_record_failure(v_ip_key, 10, 600, 600);
    end if;
    return jsonb_build_object('ok', false, 'code', 'ADMIN_UNAUTHORIZED');
  end if;

  delete from public.rate_limit_counters
   where bucket_key = v_uid_key
      or (v_ip_key is not null and bucket_key = v_ip_key);

  return jsonb_build_object('ok', true);
end;
$function$;

create or replace function public._admin_assert(p_key text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v text;
begin
  select value into v from public.app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    raise exception 'ADMIN_NOT_CONFIGURED';
  end if;
  if trim(coalesce(p_key, '')) <> trim(v) then
    raise exception 'ADMIN_UNAUTHORIZED';
  end if;
end;
$function$;

revoke all on function public.admin_verify_key(text) from public, anon;
grant execute on function public.admin_verify_key(text) to authenticated, service_role;
revoke all on function public._admin_assert(text) from public, anon, authenticated;
