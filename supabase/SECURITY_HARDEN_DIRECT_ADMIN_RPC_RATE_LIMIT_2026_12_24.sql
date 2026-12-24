-- Applied to live Supabase on 2026-12-24.
-- Ensure direct admin_* RPC calls cannot bypass admin_verify_key rate limits.
-- Failed keys through privileged RPCs increment the same per-user/per-IP
-- buckets; the internal assertion remains non-callable by client roles.

create or replace function public._admin_assert(p_key text)
returns void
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
  v_uid_key := case when v_uid is null then null
                    else 'admin-login:uid:' || v_uid::text end;
  v_ip_key := case when v_ip is null or v_ip = 'unknown' then null
                   else 'admin-login:ip:' || v_ip end;

  if (v_uid_key is not null and public.rate_limit_blocked(v_uid_key))
     or (v_ip_key is not null and public.rate_limit_blocked(v_ip_key)) then
    raise exception 'ADMIN_RATE_LIMIT';
  end if;

  select value into v from public.app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    raise exception 'ADMIN_NOT_CONFIGURED';
  end if;

  if trim(coalesce(p_key, '')) <> trim(v) then
    if v_uid_key is not null then
      perform public.rate_limit_record_failure(v_uid_key, 10, 600, 600);
    end if;
    if v_ip_key is not null then
      perform public.rate_limit_record_failure(v_ip_key, 10, 600, 600);
    end if;
    raise exception 'ADMIN_UNAUTHORIZED';
  end if;
end;
$function$;

revoke all on function public._admin_assert(text) from public, anon, authenticated;
