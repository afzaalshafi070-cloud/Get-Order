-- Correct stale rider duty locks by checking the same active-delivery
-- criteria used by rider_portal_list_orders.
create or replace function public.rider_portal_set_duty(
  p_portal_token text,
  p_duty_status text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'vault', 'pg_temp'
as $function$
declare
  ps public.rider_portal_sessions%rowtype;
  r public.riders%rowtype;
  v_active_status text;
  thash text := encode(digest(trim(p_portal_token), 'sha256'), 'hex');
begin
  select * into ps
  from public.rider_portal_sessions
  where token_hash = thash
    and auth_user_id = auth.uid()
    and revoked_at is null
    and last_seen_at > now() - interval '30 days';

  if not found then
    raise exception 'RIDER_SESSION_EXPIRED';
  end if;

  if p_duty_status is null or p_duty_status not in ('OFF_DUTY', 'AVAILABLE') then
    raise exception 'INVALID_DUTY_STATUS';
  end if;

  select * into r
  from public.riders
  where id = ps.rider_id and is_active = true
  for update;

  if not found then
    raise exception 'RIDER_NOT_FOUND';
  end if;

  -- Match the rider portal's visible active-delivery definition. Terminal
  -- restaurant order states (such as served) must not leave a stale duty lock.
  select o.assignment_status
    into v_active_status
  from public.orders o
  where o.assigned_rider_id = ps.rider_id
    and o.fulfillment = 'delivery'
    and lower(coalesce(o.status, '')) in ('pending', 'cooking')
    and o.assignment_status in ('ASSIGNED', 'ACCEPTED', 'PICKING_UP', 'OUT_FOR_DELIVERY')
  order by case o.assignment_status
    when 'OUT_FOR_DELIVERY' then 4
    when 'PICKING_UP' then 3
    when 'ACCEPTED' then 2
    when 'ASSIGNED' then 1
    else 0
  end desc, o.created_at desc
  limit 1;

  if v_active_status is not null then
    if p_duty_status = 'OFF_DUTY' then
      raise exception 'DUTY_BLOCKED_ASSIGNED_ORDER';
    end if;

    update public.riders
       set duty_status = v_active_status,
           last_seen_at = now(),
           updated_at = now()
     where id = r.id;

    update public.rider_portal_sessions
       set last_seen_at = now()
     where id = ps.id;

    return jsonb_build_object('ok', true, 'duty_status', v_active_status);
  end if;

  update public.riders
     set duty_status = p_duty_status,
         last_available_at = case
           when p_duty_status = 'AVAILABLE' then now()
           else last_available_at
         end,
         last_seen_at = now(),
         updated_at = now()
   where id = r.id;

  update public.rider_portal_sessions
     set last_seen_at = now()
   where id = ps.id;

  if p_duty_status = 'AVAILABLE' then
    perform public.dispatch_waiting_deliveries_impl(ps.restaurant_id, 50);
  end if;

  select duty_status into r.duty_status
  from public.riders
  where id = r.id;

  return jsonb_build_object('ok', true, 'duty_status', r.duty_status);
end;
$function$;
