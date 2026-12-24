-- Keep order-level paid state synchronized with the verified payment ledger.
-- Cash collection is recorded as a VERIFIED order_payments row, not a bare
-- orders.paid_at update. QR payments continue through staff_review_payment.

create or replace function public.staff_mark_order_paid(
  p_session_id uuid,
  p_tab_secret text,
  p_order_id uuid,
  p_payment_method text default 'CASH'
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  op order_payments%rowtype;
  v_uid uuid := auth.uid();
  v_method text := upper(trim(coalesce(p_payment_method, '')));
  v_previous_status text;
begin
  s := assert_staff_for_session(p_session_id, p_tab_secret);

  if v_method <> 'CASH' then
    raise exception 'CASH_METHOD_REQUIRED_USE_QR_VERIFICATION';
  end if;

  select * into o
  from orders
  where id = p_order_id and session_id = p_session_id
  for update;

  if not found then
    raise exception 'ORDER_NOT_FOUND';
  end if;
  if o.status <> 'served' then
    raise exception 'ORDER_NOT_SERVED';
  end if;
  if o.status = 'cancelled' then
    raise exception 'ORDER_NOT_PAYABLE';
  end if;

  select * into op
  from order_payments
  where order_id = o.id
  for update;

  if o.paid_at is not null then
    return jsonb_build_object('ok', true, 'status', 'PAID', 'already_paid', true);
  end if;

  if found and op.status = 'PAYMENT_CLAIMED' then
    raise exception 'QR_PAYMENT_REVIEW_PENDING';
  end if;

  if found and op.status = 'VERIFIED' then
    update orders
    set paid_at = coalesce(paid_at, op.verified_at, now()),
        payment_status = 'paid',
        payment_method = lower(op.method_code),
        updated_at = now()
    where id = o.id;

    return jsonb_build_object('ok', true, 'status', 'PAID', 'method', op.method_code);
  end if;

  v_previous_status := case when found then op.status else null end;

  if found then
    update order_payments
    set method_code = 'CASH',
        method_name = 'Cash',
        amount = o.total,
        status = 'VERIFIED',
        verified_by = v_uid,
        verified_at = now(),
        rejected_at = null,
        rejection_reason = null,
        updated_at = now()
    where id = op.id;
  else
    insert into order_payments (
      order_id, session_id, restaurant_id, method_code, method_name,
      amount, status, verified_by, verified_at
    ) values (
      o.id, o.session_id, s.restaurant_id, 'CASH', 'Cash',
      o.total, 'VERIFIED', v_uid, now()
    );
  end if;

  perform _payment_audit(
    o.id, s.restaurant_id, 'CASH_RECEIVED',
    v_previous_status, 'VERIFIED', 'staff', v_uid,
    o.total, 'CASH', null
  );

  update orders
  set paid_at = now(),
      payment_status = 'paid',
      payment_method = 'cash',
      updated_at = now()
  where id = o.id;

  return jsonb_build_object('ok', true, 'order_id', o.id, 'status', 'PAID', 'method', 'CASH');
end
$function$;

revoke all on function public.staff_mark_order_paid(uuid, text, uuid, text) from public, anon;
grant execute on function public.staff_mark_order_paid(uuid, text, uuid, text) to authenticated;

-- QR verification must update the same order-level paid fields as cash receipt.
create or replace function public.staff_review_payment(
  p_session_id uuid,
  p_tab_secret text,
  p_order_id uuid,
  p_decision text,
  p_reason text default null
)
returns jsonb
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

    update orders set
      payment_status='paid',
      payment_method=lower(op.method_code),
      paid_at=coalesce(paid_at, now()),
      updated_at=now()
    where id=o.id;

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
