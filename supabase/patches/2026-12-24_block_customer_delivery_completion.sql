-- Prevent customer RPC from bypassing rider PIN verification for delivery orders.
-- Dine-in and takeaway customer completion behavior remains unchanged.
create or replace function public.customer_mark_served(p_order_id uuid)
returns public.orders
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row public.orders%rowtype;
begin
  update public.orders
     set status = 'served'
   where id = p_order_id
     and customer_user_id = auth.uid()
     and status in ('pending', 'cooking')
     and coalesce(fulfillment, '') <> 'delivery'
  returning * into v_row;

  if not found then
    raise exception 'Order cannot be completed through customer flow';
  end if;

  return v_row;
end;
$$;

revoke all on function public.customer_mark_served(uuid) from public;
grant execute on function public.customer_mark_served(uuid) to authenticated;
