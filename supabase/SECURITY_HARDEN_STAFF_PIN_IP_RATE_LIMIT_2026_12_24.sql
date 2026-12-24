-- Get Order security hardening
-- Date: 2026-12-24
-- Staff PIN login: add a per-restaurant + IP failure bucket in addition to
-- the existing per-authenticated-user bucket. This limits PIN guessing while
-- avoiding a global lockout across all restaurants.
--
-- Limits:
--   per user + restaurant: 5 invalid PINs / 15 minutes, 15-minute cooldown
--   per IP + restaurant: 30 invalid PINs / 15 minutes, 15-minute cooldown
-- Successful login clears only the user's bucket, not the shared IP bucket.
-- Unknown IPs fall back to the per-user limit.
-- Frontend contract and UI are unchanged.

create or replace function public.staff_login(
  p_restaurant_name text,
  p_pin text,
  p_activation_code text default ''::text,
  p_tab_secret text default ''::text,
  p_silent boolean default false,
  p_device_token text default ''::text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_ip text := public.rate_limit_client_ip();
  v_uid_bucket text;
  v_ip_bucket text;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(v_slug) < 2 or length(v_slug) > 80 then raise exception 'INVALID_RESTAURANT'; end if;

  v_uid_bucket := 'staff-pin:uid:' || encode(digest(v_slug || ':' || v_uid::text, 'sha256'), 'hex');
  v_ip_bucket := case when v_ip is null or v_ip = 'unknown' then null
    else 'staff-pin:ip:' || encode(digest(v_slug || ':' || v_ip, 'sha256'), 'hex') end;

  if public.rate_limit_blocked(v_uid_bucket)
     or (v_ip_bucket is not null and public.rate_limit_blocked(v_ip_bucket)) then
    raise exception 'STAFF_LOGIN_TEMPORARILY_BLOCKED';
  end if;

  begin
    v_result := public._staff_login_unratelimited(
      p_restaurant_name, p_pin, p_activation_code, p_tab_secret, p_silent, p_device_token
    );
  exception when others then
    if sqlerrm = 'INVALID_PIN' then
      perform public.rate_limit_record_failure(v_uid_bucket, 5, 900, 900);
      if v_ip_bucket is not null then
        perform public.rate_limit_record_failure(v_ip_bucket, 30, 900, 900);
      end if;
    end if;
    raise;
  end;

  delete from public.rate_limit_counters where bucket_key = v_uid_bucket;
  return v_result;
end;
$function$;

revoke all on function public.staff_login(text,text,text,text,boolean,text) from public;
grant execute on function public.staff_login(text,text,text,text,boolean,text) to authenticated, service_role;

-- Live verification: anon EXECUTE=false; authenticated=true; service_role=true.
-- Search path is pinned to public, extensions, pg_temp.
