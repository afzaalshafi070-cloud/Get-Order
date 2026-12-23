-- Phase 9: Optional customer GPS coordinates for delivery orders.
-- Additive RPC wrapper. Existing place_customer_order remains unchanged for all
-- existing clients and workflows. GPS is optional; address/area validation remains
-- enforced by the original RPC.
create or replace function public.place_customer_order_with_location(
  p_session_id uuid,
  p_table_id text,
  p_items jsonb,
  p_note text default '',
  p_fulfillment text default null,
  p_customer_name text default null,
  p_customer_phone text default null,
  p_customer_address text default null,
  p_area_name text default null,
  p_customer_lat double precision default null,
  p_customer_lng double precision default null
) returns public.orders
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_order public.orders%rowtype;
begin
  if (p_customer_lat is null) <> (p_customer_lng is null) then
    raise exception 'Both customer GPS coordinates are required together';
  end if;
  if p_customer_lat is not null and (
    p_customer_lat < -90 or p_customer_lat > 90
    or p_customer_lng < -180 or p_customer_lng > 180
  ) then
    raise exception 'Invalid customer GPS coordinates';
  end if;

  v_order := public.place_customer_order(
    p_session_id, p_table_id, p_items, p_note, p_fulfillment,
    p_customer_name, p_customer_phone, p_customer_address, p_area_name
  );

  if p_fulfillment = 'delivery' and p_customer_lat is not null then
    update public.orders
       set customer_lat = p_customer_lat,
           customer_lng = p_customer_lng
     where id = v_order.id
       and customer_user_id = auth.uid()
       and session_id = p_session_id
    returning * into v_order;
    if not found then
      raise exception 'Could not attach customer location to this order';
    end if;
  end if;

  return v_order;
end;
$$;

revoke all on function public.place_customer_order_with_location(
  uuid, text, jsonb, text, text, text, text, text, text, double precision, double precision
) from public;
grant execute on function public.place_customer_order_with_location(
  uuid, text, jsonb, text, text, text, text, text, text, double precision, double precision
) to authenticated;

notify pgrst, 'reload schema';
