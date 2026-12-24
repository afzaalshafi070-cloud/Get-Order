-- Prevent payment initiation, claims, or staff verification for cancelled orders
-- and already-completed delivery orders. Dine-in/takeaway payments may still
-- be settled after service, preserving pay-after-meal workflows.
begin;

create or replace function public.customer_begin_online_payment(
  p_session_id uuid, p_table_id text, p_order_id uuid, p_method_id uuid
) returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  m restaurant_payment_methods%rowtype;
  op order_payments%rowtype;
begin
  s := _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  -- Serialize payment actions with staff order-state changes.
  select ord.* into o from public.orders as ord where ord.id=o.id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into m from restaurant_payment_methods
  where id=p_method_id and restaurant_id=s.restaurant_id and is_enabled;
  if not found then raise exception 'PAYMENT_METHOD_UNAVAILABLE'; end if;

  select * into op from order_payments where order_id=o.id for update;
  if found then
    if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
    if op.status='PAYMENT_CLAIMED' then
      return jsonb_build_object('ok',true,'status',op.status);
    end if;
    update order_payments set
      payment_method_id=m.id,method_code=m.method_code,method_name=m.display_name,
      amount=o.total,status='PAYMENT_PENDING',rejected_at=null,rejection_reason=null,updated_at=now()
    where id=op.id;
  else
    insert into order_payments(
      order_id,session_id,restaurant_id,payment_method_id,method_code,method_name,amount,status
    ) values (
      o.id,s.id,s.restaurant_id,m.id,m.method_code,m.display_name,o.total,'PAYMENT_PENDING'
    );
  end if;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_METHOD_SELECTED',op.status,'PAYMENT_PENDING',
    'customer',auth.uid(),o.total,m.method_code,null
  );
  return jsonb_build_object('ok',true,'status','PAYMENT_PENDING');
end
$function$;

create or replace function public.customer_submit_payment_claim(
  p_session_id uuid, p_table_id text, p_order_id uuid
) returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
begin
  s := _payment_assert_customer(p_session_id,p_table_id);
  o := _payment_load_customer_order(p_session_id,p_order_id);
  -- Serialize payment actions with staff order-state changes.
  select ord.* into o from public.orders as ord where ord.id=o.id for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op from order_payments where order_id=o.id for update;
  if not found then raise exception 'PAYMENT_NOT_STARTED'; end if;
  if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
  if op.status='PAYMENT_CLAIMED' then
    return jsonb_build_object('ok',true,'status',op.status);
  end if;
  if op.claimed_at is not null and op.claimed_at > now()-interval '20 seconds' then
    raise exception 'CLAIM_TOO_FREQUENT';
  end if;
  if op.claim_count >= 10 then raise exception 'CLAIM_LIMIT_REACHED'; end if;

  update order_payments set
    status='PAYMENT_CLAIMED',claimed_at=now(),claim_count=claim_count+1,
    rejection_reason=null,updated_at=now()
  where id=op.id;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_CLAIMED',op.status,'PAYMENT_CLAIMED',
    'customer',auth.uid(),op.amount,op.method_code,null
  );
  return jsonb_build_object('ok',true,'status','PAYMENT_CLAIMED');
end
$function$;

create or replace function public.staff_review_payment(
  p_session_id uuid, p_tab_secret text, p_order_id uuid,
  p_decision text, p_reason text default null
) returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  uid uuid := auth.uid();
  v_reason text := nullif(trim(coalesce(p_reason,'')),'');
  v_pin text := null;
begin
  s := assert_staff_for_session(p_session_id,p_tab_secret);
  if p_decision not in ('VERIFY','REJECT') then raise exception 'INVALID_DECISION'; end if;

  select * into o from orders where id=p_order_id for update;
  if not found or not exists(
    select 1 from sessions se where se.id=o.session_id and se.restaurant_id=s.restaurant_id
  ) then
    raise exception 'ORDER_NOT_FOUND';
  end if;

  if o.status='cancelled' or (o.fulfillment='delivery' and o.status='served') then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op from order_payments where order_id=o.id for update;
  if not found then raise exception 'PAYMENT_NOT_FOUND'; end if;
  if op.status='VERIFIED' then raise exception 'PAYMENT_ALREADY_VERIFIED'; end if;
  if op.status<>'PAYMENT_CLAIMED' then raise exception 'PAYMENT_NOT_CLAIMED'; end if;

  if p_decision='VERIFY' then
    update order_payments set
      status='VERIFIED',verified_by=uid,verified_at=now(),
      rejected_at=null,rejection_reason=null,updated_at=now()
    where id=op.id;

    perform _payment_audit(
      o.id,s.restaurant_id,'PAYMENT_VERIFIED',op.status,'VERIFIED',
      'staff',uid,op.amount,op.method_code,null
    );

    if o.fulfillment='delivery' then
      v_pin := _issue_delivery_pin(o.id,s.restaurant_id,uid);
    end if;
    return jsonb_build_object(
      'ok',true,'order_id',o.id,'status','VERIFIED','delivery_pin',v_pin
    );
  end if;

  if v_reason is null or length(v_reason)<3 or length(v_reason)>300 then
    raise exception 'REJECTION_REASON_REQUIRED';
  end if;

  update order_payments set
    status='REJECTED',rejected_at=now(),rejection_reason=v_reason,updated_at=now()
  where id=op.id;

  perform _payment_audit(
    o.id,s.restaurant_id,'PAYMENT_REJECTED',op.status,'REJECTED',
    'staff',uid,op.amount,op.method_code,v_reason
  );
  return jsonb_build_object('ok',true,'order_id',o.id,'status','REJECTED');
end
$function$;

commit;
