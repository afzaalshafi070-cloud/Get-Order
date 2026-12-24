-- Repair delivery completion timestamp for rider PIN verification.
-- Safe, additive function replacement. Does not modify historical order rows.
-- Apply this SQL to the production Supabase project after reviewing the PR.

create or replace function public.rider_portal_verify_delivery_pin(
  p_portal_token text,
  p_order_id uuid,
  p_pin text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'vault', 'pg_temp'
as $function$
declare
  ps rider_portal_sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  pin_row order_delivery_pins%rowtype;
  thash text := encode(digest(trim(p_portal_token),'sha256'),'hex');
  v_pin text := trim(coalesce(p_pin,''));
  v_left int;
begin
  select * into ps
  from rider_portal_sessions
  where token_hash=thash
    and auth_user_id=auth.uid()
    and revoked_at is null
    and last_seen_at>now()-interval '30 days';

  if not found then raise exception 'RIDER_SESSION_EXPIRED'; end if;
  if v_pin !~ '^[0-9]{5}$' then
    return jsonb_build_object('ok',false,'error','INVALID_VERIFICATION_CODE');
  end if;

  select * into o
  from orders
  where id=p_order_id and assigned_rider_id=ps.rider_id
  for update;

  if not found then raise exception 'ORDER_NOT_ASSIGNED_TO_YOU'; end if;
  if o.fulfillment is distinct from 'delivery' then raise exception 'NOT_DELIVERY_ORDER'; end if;
  if o.assignment_status not in ('ACCEPTED','PICKING_UP','OUT_FOR_DELIVERY') then
    raise exception 'ORDER_NOT_READY_FOR_DELIVERY';
  end if;

  select * into op from order_payments where order_id=o.id;
  if found and op.status<>'VERIFIED' then raise exception 'PAYMENT_NOT_VERIFIED'; end if;

  select * into pin_row
  from order_delivery_pins
  where order_id=o.id and used_at is null and invalidated_at is null
  for update;

  if not found then raise exception 'PIN_NOT_ISSUED'; end if;
  if pin_row.expires_at <= now() then return jsonb_build_object('ok',false,'error','PIN_EXPIRED'); end if;
  if pin_row.attempts >= pin_row.max_attempts then return jsonb_build_object('ok',false,'error','PIN_LOCKED'); end if;

  update order_delivery_pins set attempts=attempts+1 where id=pin_row.id;
  pin_row.attempts := pin_row.attempts + 1;

  if crypt(v_pin,pin_row.pin_hash) <> pin_row.pin_hash then
    perform _payment_audit(o.id,ps.restaurant_id,'DELIVERY_PIN_FAILED',null,null,'rider',auth.uid(),null,null,null);
    v_left := greatest(pin_row.max_attempts - pin_row.attempts, 0);
    return jsonb_build_object(
      'ok',false,
      'error',case when v_left=0 then 'PIN_LOCKED' else 'INVALID_VERIFICATION_CODE' end,
      'attempts_remaining',v_left
    );
  end if;

  -- Correct PIN: consume once and complete the delivery with a timestamp.
  update order_delivery_pins
  set used_at=now(),rider_id=ps.rider_id
  where id=pin_row.id;

  update orders
  set status='served',
      assignment_status='DELIVERED',
      delivered_at=coalesce(delivered_at,now()),
      updated_at=now()
  where id=o.id;

  update riders
  set duty_status='AVAILABLE',
      last_delivered_at=now(),
      last_available_at=now(),
      last_seen_at=now(),
      deliveries_completed_count=deliveries_completed_count+1,
      updated_at=now()
  where id=ps.rider_id;

  update rider_assignment_history
  set status='DELIVERED',completed_at=now()
  where order_id=o.id
    and rider_id=ps.rider_id
    and status not in('DELIVERED','CANCELLED');

  update rider_portal_sessions set last_seen_at=now() where id=ps.id;
  perform _payment_audit(o.id,ps.restaurant_id,'DELIVERY_VERIFIED',null,null,'rider',auth.uid(),null,null,null);
  perform dispatch_waiting_deliveries(ps.restaurant_id,50);

  return jsonb_build_object('ok',true,'order_id',o.id,'message','Delivery Successfully Verified');
end
$function$;

revoke all on function public.rider_portal_verify_delivery_pin(text,uuid,text) from public;
