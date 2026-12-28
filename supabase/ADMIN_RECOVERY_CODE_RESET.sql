-- Admin-only one-time Recovery Code rotation.
-- The raw code is returned only by this RPC response and is never written to audit logs.
create or replace function public.admin_reset_recovery_code(
  p_admin_key text,
  p_restaurant_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $function$
declare
  v_id text := lower(trim(coalesce(p_restaurant_id, '')));
  v_code text;
  v_registered_via text;
begin
  perform public._admin_assert(p_admin_key);

  if v_id = '' then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;

  select registered_via
    into v_registered_via
  from public.restaurant_plans
  where restaurant_id = v_id
  for update;

  if not found then
    raise exception 'RESTAURANT_NOT_FOUND';
  end if;

  if v_registered_via is distinct from 'self' then
    raise exception 'RECOVERY_NOT_REQUIRED';
  end if;

  v_code := 'RC-' || upper(substr(encode(gen_random_bytes(8), 'hex'), 1, 16));

  update public.restaurant_plans
  set recovery_hash = encode(digest(upper(trim(v_code)), 'sha256'), 'hex'),
      updated_at = now()
  where restaurant_id = v_id;

  insert into public.admin_audit_log(action_type, restaurant_id, result, details)
  values (
    'reset_recovery_code',
    v_id,
    'success',
    jsonb_build_object('method', 'admin_one_time_rotation')
  );

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'recovery_code', v_code
  );
end;
$function$;

-- Match the existing production admin RPC access model:
-- Supabase anonymous-auth users receive the authenticated database role.
revoke all on function public.admin_reset_recovery_code(text, text) from public, anon;
grant execute on function public.admin_reset_recovery_code(text, text) to authenticated;
