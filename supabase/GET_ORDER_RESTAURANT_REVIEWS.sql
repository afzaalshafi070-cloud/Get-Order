-- Get Order: customer restaurant reviews with admin moderation.
-- Safe to run once; all public table access remains blocked by RLS.

create table if not exists public.restaurant_reviews (
  id uuid primary key default gen_random_uuid(),
  restaurant_id text not null,
  order_id uuid not null unique references public.orders(id) on delete cascade,
  customer_user_id uuid,
  display_name text not null default 'Customer',
  stars integer not null check (stars between 1 and 5),
  review_text text not null default '',
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by text
);

create index if not exists restaurant_reviews_public_idx
  on public.restaurant_reviews (restaurant_id, status, created_at desc);

alter table public.restaurant_reviews enable row level security;
revoke all on public.restaurant_reviews from anon, authenticated, public;

create or replace function public.customer_submit_restaurant_review(
  p_restaurant_id text,
  p_qr_secret text,
  p_table_id text,
  p_order_id uuid,
  p_stars integer,
  p_review_text text default '',
  p_display_name text default 'Customer'
) returns uuid
language plpgsql security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_session_id uuid;
  v_review_id uuid;
begin
  if p_stars not between 1 and 5 then raise exception 'Invalid rating'; end if;
  if length(coalesce(p_review_text,'')) > 500 then raise exception 'Review is too long'; end if;
  select s.id into v_session_id from public.sessions s
   where s.restaurant_id = p_restaurant_id and s.qr_secret = p_qr_secret and s.is_active = true
   limit 1;
  if v_session_id is null then raise exception 'Invalid customer session'; end if;
  if not exists (
    select 1 from public.orders o where o.id = p_order_id
      and o.session_id = v_session_id
      and o.table_id = p_table_id and o.status = 'served'
  ) then raise exception 'Only completed orders can be reviewed'; end if;
  insert into public.restaurant_reviews (
    restaurant_id, order_id, customer_user_id, display_name, stars, review_text
  ) values (
    p_restaurant_id, p_order_id, auth.uid(),
    left(coalesce(nullif(trim(p_display_name),''),'Customer'),60),
    p_stars, trim(coalesce(p_review_text,''))
  ) returning id into v_review_id;
  return v_review_id;
exception when unique_violation then
  raise exception 'This order has already been reviewed';
end;
$$;

create or replace function public.customer_list_restaurant_reviews(p_restaurant_id text)
returns table (average_rating numeric, review_count bigint, id uuid, display_name text, stars integer, review_text text, created_at timestamptz)
language sql stable security definer
set search_path = public, extensions, pg_temp
as $$
  select
    coalesce((select round(avg(r.stars)::numeric,1) from public.restaurant_reviews r where r.restaurant_id=p_restaurant_id and r.status='approved'),0),
    (select count(*) from public.restaurant_reviews r where r.restaurant_id=p_restaurant_id and r.status='approved'),
    r.id, r.display_name, r.stars, r.review_text, r.created_at
  from public.restaurant_reviews r
  where r.restaurant_id=p_restaurant_id and r.status='approved'
  order by r.created_at desc
  limit 8;
$$;

create or replace function public.admin_list_restaurant_reviews(p_admin_key text, p_status text default 'pending')
returns table (id uuid, restaurant_id text, restaurant_name text, order_id uuid, display_name text, stars integer, review_text text, status text, created_at timestamptz)
language plpgsql security definer
set search_path = public, extensions, pg_temp
as $$
begin
  perform _admin_assert(p_admin_key);
  return query
    select r.id, r.restaurant_id, coalesce(rt.restaurant_name, r.restaurant_id), r.order_id,
      r.display_name, r.stars, r.review_text, r.status, r.created_at
    from public.restaurant_reviews r
    left join lateral (select ss.restaurant_name from public.sessions ss where ss.restaurant_id=r.restaurant_id order by ss.created_at desc limit 1) rt on true
    where p_status is null or p_status='' or r.status=p_status
    order by r.created_at desc limit 250;
end;
$$;

create or replace function public.admin_moderate_restaurant_review(p_admin_key text, p_review_id uuid, p_action text)
returns boolean
language plpgsql security definer
set search_path = public, extensions, pg_temp
as $$
begin
  perform _admin_assert(p_admin_key);
  if p_action not in ('approve','reject') then raise exception 'Invalid action'; end if;
  update public.restaurant_reviews
    set status=case when p_action='approve' then 'approved' else 'rejected' end,
        reviewed_at=now(), reviewed_by='admin'
    where id=p_review_id;
  return found;
end;
$$;

revoke all on function public.customer_submit_restaurant_review(text,text,text,uuid,integer,text,text) from public, anon;
revoke all on function public.customer_list_restaurant_reviews(text) from public, anon;
revoke all on function public.admin_list_restaurant_reviews(text,text) from public, anon;
revoke all on function public.admin_moderate_restaurant_review(text,uuid,text) from public, anon;
grant execute on function public.customer_submit_restaurant_review(text,text,text,uuid,integer,text,text) to authenticated;
grant execute on function public.customer_list_restaurant_reviews(text) to authenticated;
grant execute on function public.admin_list_restaurant_reviews(text,text) to authenticated;
grant execute on function public.admin_moderate_restaurant_review(text,uuid,text) to authenticated;
