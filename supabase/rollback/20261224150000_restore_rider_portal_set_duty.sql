-- Emergency rollback for 20261224150000_fix_rider_duty_stale_assignment.sql
-- Restores the exact rider_portal_set_duty definition captured from production
-- before the forward migration. Apply only after reviewing a verified regression.
CREATE OR REPLACE FUNCTION public.rider_portal_set_duty(p_portal_token text, p_duty_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'vault', 'pg_temp'
AS $function$
declare
  ps rider_portal_sessions%rowtype;
  r riders%rowtype;
  thash text := encode(digest(trim(p_portal_token), 'sha256'), 'hex');
begin
  select * into ps from rider_portal_sessions
  where token_hash = thash and auth_user_id = auth.uid() and revoked_at is null and last_seen_at > now() - interval '30 days';
  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;

  if p_duty_status not in ('OFF_DUTY', 'AVAILABLE') then raise exception 'INVALID_DUTY_STATUS'; end if;

  select * into r from riders where id = ps.rider_id and is_active = true for update;
  if not found then raise exception 'RIDER_NOT_FOUND'; end if;

  -- Rider already has an assigned order (not yet finished)
  if r.duty_status = 'ASSIGNED' then
    update rider_portal_sessions set last_seen_at = now() where id = ps.id;
    if p_duty_status = 'AVAILABLE' then
      -- Staying on duty with the current order. Nothing to change.
      return jsonb_build_object('ok', true, 'duty_status', 'ASSIGNED');
    end if;
    raise exception 'DUTY_BLOCKED_ASSIGNED_ORDER';
  end if;

  update riders
  set duty_status = p_duty_status,
      last_available_at = case when p_duty_status = 'AVAILABLE' then now() else last_available_at end,
      last_seen_at = now(),
      updated_at = now()
  where id = r.id;

  update rider_portal_sessions set last_seen_at = now() where id = ps.id;

  if p_duty_status = 'AVAILABLE' then
    perform dispatch_waiting_deliveries(ps.restaurant_id, 50);
  end if;

  -- Return the real status (dispatch may have assigned an order just now)
  select duty_status into r.duty_status from riders where id = r.id;
  return jsonb_build_object('ok', true, 'duty_status', r.duty_status);
end $function$;
