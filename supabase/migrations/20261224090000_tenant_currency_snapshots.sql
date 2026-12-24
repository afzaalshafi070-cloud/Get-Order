-- Get Order: tenant currency and immutable order/payment snapshots.
-- DRAFT ONLY. Do not apply to production until historical PKR treatment is approved
-- and the SQL regression suite has been run against an isolated local database.
--
-- Existing orders/payments will receive PKR via the column defaults. This reflects
-- the current Pakistan-only production configuration, but remains an explicit
-- release approval gate. Orphan orders are NOT assigned a tenant; they retain PKR.

begin;

alter table public.restaurant_plans
  add column if not exists currency_code text not null default 'PKR',
  add column if not exists country_code text not null default 'PK',
  add column if not exists locale text not null default 'en-PK',
  add column if not exists time_zone text not null default 'Asia/Karachi';

alter table public.orders
  add column if not exists currency_code text not null default 'PKR';

alter table public.order_payments
  add column if not exists currency_code text not null default 'PKR';

alter table public.restaurant_plans
  add constraint restaurant_plans_currency_code_format_chk
    check (currency_code ~ '^[A-Z]{3}$') not valid,
  add constraint restaurant_plans_country_code_format_chk
    check (country_code ~ '^[A-Z]{2}$') not valid,
  add constraint restaurant_plans_locale_format_chk
    check (length(locale) between 2 and 35),
  add constraint restaurant_plans_time_zone_not_empty_chk
    check (length(trim(time_zone)) between 1 and 100);

alter table public.orders
  add constraint orders_currency_code_format_chk
    check (currency_code ~ '^[A-Z]{3}$') not valid;

alter table public.order_payments
  add constraint order_payments_currency_code_format_chk
    check (currency_code ~ '^[A-Z]{3}$') not valid;

alter table public.restaurant_plans
  validate constraint restaurant_plans_currency_code_format_chk;
alter table public.restaurant_plans
  validate constraint restaurant_plans_country_code_format_chk;
alter table public.restaurant_plans
  validate constraint restaurant_plans_locale_format_chk;
alter table public.restaurant_plans
  validate constraint restaurant_plans_time_zone_not_empty_chk;
alter table public.orders
  validate constraint orders_currency_code_format_chk;
alter table public.order_payments
  validate constraint order_payments_currency_code_format_chk;

comment on column public.restaurant_plans.currency_code is
  'Tenant default ISO 4217 currency code for new orders. Existing orders retain their snapshot.';
comment on column public.restaurant_plans.country_code is
  'Tenant ISO 3166-1 alpha-2 country code.';
comment on column public.restaurant_plans.locale is
  'Tenant BCP 47 locale used for formatting.';
comment on column public.restaurant_plans.time_zone is
  'Tenant IANA time-zone identifier.';
comment on column public.orders.currency_code is
  'Immutable currency snapshot captured when the order is created.';
comment on column public.order_payments.currency_code is
  'Immutable currency snapshot copied from the linked order when payment is first created.';

create or replace function public.snapshot_order_currency()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_currency text;
begin
  if tg_op = 'UPDATE' then
    new.currency_code := old.currency_code;
    return new;
  end if;

  select rp.currency_code
    into v_currency
    from public.sessions s
    left join public.restaurant_plans rp
      on rp.restaurant_id = s.restaurant_id
   where s.id = new.session_id;

  new.currency_code := coalesce(v_currency, 'PKR');
  return new;
end;
$function$;

create or replace function public.snapshot_order_payment_currency()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_currency text;
begin
  if tg_op = 'UPDATE' then
    new.currency_code := old.currency_code;
    return new;
  end if;

  select o.currency_code
    into v_currency
    from public.orders o
   where o.id = new.order_id;

  if v_currency is null then
    raise exception 'ORDER_CURRENCY_SNAPSHOT_NOT_FOUND'
      using errcode = '23503';
  end if;

  new.currency_code := v_currency;
  return new;
end;
$function$;

revoke all on function public.snapshot_order_currency() from public, anon, authenticated;
revoke all on function public.snapshot_order_payment_currency() from public, anon, authenticated;

drop trigger if exists trg_orders_currency_snapshot on public.orders;
create trigger trg_orders_currency_snapshot
before insert or update of currency_code on public.orders
for each row execute function public.snapshot_order_currency();

drop trigger if exists trg_order_payments_currency_snapshot on public.order_payments;
create trigger trg_order_payments_currency_snapshot
before insert or update of currency_code on public.order_payments
for each row execute function public.snapshot_order_payment_currency();

commit;
