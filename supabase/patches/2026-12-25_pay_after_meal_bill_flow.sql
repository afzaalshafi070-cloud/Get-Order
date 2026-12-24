-- Order-specific dine-in bill requests and customer-side pay-after-meal QR selection.
begin;

alter table public.alerts
  add column if not exists order_id uuid references public.orders(id) on delete cascade;

create index if not exists alerts_order_id_open_idx
  on public.alerts(order_id, created_at desc)
  where type = 'bill' and resolved = false;

create or replace function public.customer_request_order_bill(
  p_session_id uuid, p_table_id text, p_order_id uuid
) returns jsonb
language plpgsql security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  a alerts%rowtype;
  v_count integer;
begin
  s := _payment_assert_customer(p_session_id, p_table_id);
  o := _payment_load_customer_order(p_session_id, p_order_id);
  if o.session_id <> s.id or o.table_id <> trim(p_table_id) then raise exception 'ORDER_NOT_FOUND'; end if;
  if coalesce(o.fulfillment, 'dine_in') <> 'dine_in'
     or lower(o.table_id) like 'takeaway%' or lower(o.table_id) like 'delivery%' then
    raise exception 'BILL_REQUEST_DINE_IN_ONLY';
  end if;
  if o.status <> 'served' then raise exception 'ORDER_NOT_SERVED'; end if;
  if o.paid_at is not null then raise exception 'ORDER_ALREADY_PAID'; end if;

  select * into a from alerts
  where order_id = o.id and type = 'bill' and resolved = false
  order by created_at desc limit 1 for update;
  if found then return jsonb_build_object('ok', true, 'requested', true, 'created_at', a.created_at); end if;

  select count(*) into v_count from alerts
  where session_id = s.id and table_id = trim(p_table_id)
    and created_at > now() - interval '60 seconds';
  if v_count >= 5 then raise exception 'RATE_LIMIT'; end if;

  insert into alerts(session_id, table_id, type, order_id)
  values (s.id, trim(p_table_id), 'bill', o.id) returning * into a;
  return jsonb_build_object('ok', true, 'requested', true, 'created_at', a.created_at);
end
$function$;

create or replace function public.customer_get_order_bill_status(
  p_session_id uuid, p_table_id text, p_order_id uuid
) returns jsonb
language plpgsql security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  s sessions%rowtype;
  o orders%rowtype;
  a alerts%rowtype;
  v_requested boolean := false;
begin
  s := _payment_assert_customer(p_session_id, p_table_id);
  o := _payment_load_customer_order(p_session_id, p_order_id);
  if o.session_id <> s.id or o.table_id <> trim(p_table_id) then raise exception 'ORDER_NOT_FOUND'; end if;

  select * into a from alerts
  where order_id = o.id and type = 'bill' and resolved = false
  order by created_at desc limit 1;
  v_requested := found;
  return jsonb_build_object('ok', true, 'requested', v_requested,
    'created_at', case when v_requested then a.created_at else null end);
end
$function$;

revoke all on function public.customer_request_order_bill(uuid,text,uuid) from public, anon;
revoke all on function public.customer_get_order_bill_status(uuid,text,uuid) from public, anon;
grant execute on function public.customer_request_order_bill(uuid,text,uuid) to authenticated;
grant execute on function public.customer_get_order_bill_status(uuid,text,uuid) to authenticated;

commit;
