-- ============================================================================
-- TABLE ORDER — READY-TO-SELL FINAL PATCH (Consolidated & Idempotent)
-- ----------------------------------------------------------------------------
-- Safe to run on an existing production database (after schema / phase SQLs).
-- Additive & non-destructive: preserves all existing restaurants, orders,
-- menus, QRs, riders, sessions, and payment records.
--
-- What this patch fixes & adds:
--   1. Fixes staff_login() menu_items copy columns (photo_url, badge,
--      stock_quantity, translations) so Shift 2+ never fails or drops photos.
--   2. Copies Costing & Inventory (raw_materials, recipes, overheads) cleanly
--      across shifts inside staff_login().
--   3. Adds persistent customer order tracking across tab closes via
--      orders.customer_token + customer_bind_order_token / customer_lookup_orders.
--   4. Adds brute-force rate limiting to Admin login (admin_verify_key +
--      admin_login_attempts).
--   5. Adds 3 commercial SaaS tiers ('starter', 'growth', 'pro') across
--      restaurant_plans, subscription_payment_requests, payment_records,
--      app_settings, Admin RPCs, and Counter Billing RPCs.
-- ============================================================================

create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. SCHEMA ADDITIONS (safe / idempotent)
-- ----------------------------------------------------------------------------
alter table menu_items add column if not exists stock_quantity int;
alter table menu_items add column if not exists translations jsonb not null default '{}'::jsonb;

alter table restaurant_plans add column if not exists plan_tier text not null default 'growth';
alter table restaurant_plans add column if not exists registered_via text not null default 'admin';
alter table restaurant_plans add column if not exists recovery_hash text;

alter table subscription_payment_requests add column if not exists plan_tier text not null default 'growth';
alter table subscription_payment_requests add column if not exists price_locked numeric(12,2);
alter table subscription_payment_requests add column if not exists currency_locked text;

alter table payment_records add column if not exists plan_tier text not null default 'growth';

alter table orders add column if not exists customer_token text;
create index if not exists idx_orders_customer_token on orders(session_id, table_id, customer_token)
  where customer_token is not null;

create table if not exists admin_login_attempts (
  id bigint generated always as identity primary key,
  attempt_key text not null default 'global',
  succeeded boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_admin_login_attempts_recent
  on admin_login_attempts(attempt_key, created_at desc);
alter table admin_login_attempts enable row level security;
drop policy if exists admin_login_attempts_deny on admin_login_attempts;
create policy admin_login_attempts_deny on admin_login_attempts
  for all to authenticated, anon using (false) with check (false);

-- ----------------------------------------------------------------------------
-- 2. TIERED PRICING DEFAULTS IN app_settings
-- ----------------------------------------------------------------------------
insert into app_settings(key, value) values
  ('currency', 'PKR'),
  ('default_grace_days', '10'),
  ('default_trial_days', '14'),
  ('default_monthly_price', '6500'),
  ('default_six_month_price', '35000'),
  ('default_yearly_price', '65000'),
  ('tier_starter_monthly', '3500'),
  ('tier_starter_six_months', '19000'),
  ('tier_starter_yearly', '35000'),
  ('tier_growth_monthly', '6500'),
  ('tier_growth_six_months', '35000'),
  ('tier_growth_yearly', '65000'),
  ('tier_pro_monthly', '12000'),
  ('tier_pro_six_months', '65000'),
  ('tier_pro_yearly', '120000')
on conflict (key) do nothing;

-- ----------------------------------------------------------------------------
-- 3. ADMIN SECURITY & RATE-LIMITED KEY VERIFICATION
-- ----------------------------------------------------------------------------
create or replace function _admin_assert(p_key text)
returns void
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v text;
  v_recent_fails int;
begin
  select count(*) into v_recent_fails
  from admin_login_attempts
  where attempt_key = 'global'
    and succeeded = false
    and created_at > now() - interval '10 minutes';

  if v_recent_fails >= 15 then
    raise exception 'ADMIN_RATE_LIMIT';
  end if;

  select value into v from app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    raise exception 'ADMIN_NOT_CONFIGURED';
  end if;
  if trim(coalesce(p_key, '')) <> trim(v) then
    raise exception 'ADMIN_UNAUTHORIZED';
  end if;
end;
$$;
revoke all on function _admin_assert(text) from public;

-- Non-throwing login verification so failed attempts commit to admin_login_attempts.
create or replace function admin_verify_key(p_admin_key text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v text;
  v_recent_fails int;
begin
  select count(*) into v_recent_fails
  from admin_login_attempts
  where attempt_key = 'global'
    and succeeded = false
    and created_at > now() - interval '10 minutes';

  if v_recent_fails >= 15 then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_RATE_LIMIT');
  end if;

  select value into v from app_settings where key = 'admin_key';
  if v is null or length(trim(v)) < 8 then
    return jsonb_build_object('ok', false, 'code', 'ADMIN_NOT_CONFIGURED');
  end if;

  if trim(coalesce(p_admin_key, '')) <> trim(v) then
    insert into admin_login_attempts(attempt_key, succeeded) values ('global', false);
    return jsonb_build_object('ok', false, 'code', 'ADMIN_UNAUTHORIZED');
  end if;

  delete from admin_login_attempts
  where attempt_key = 'global' and succeeded = false;

  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function admin_verify_key(text) from public;
grant execute on function admin_verify_key(text) to authenticated;

-- ----------------------------------------------------------------------------
-- 4. SUBSCRIPTION PRICE & TIER ACCESS HELPERS
-- ----------------------------------------------------------------------------
create or replace function get_subscription_price_info()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_currency text;
  v_s_m numeric; v_s_6 numeric; v_s_y numeric;
  v_g_m numeric; v_g_6 numeric; v_g_y numeric;
  v_p_m numeric; v_p_6 numeric; v_p_y numeric;
begin
  select coalesce(nullif(value, ''), 'PKR') into v_currency from app_settings where key = 'currency';

  select coalesce(nullif(value, '')::numeric, 3500) into v_s_m from app_settings where key = 'tier_starter_monthly';
  select coalesce(nullif(value, '')::numeric, 19000) into v_s_6 from app_settings where key = 'tier_starter_six_months';
  select coalesce(nullif(value, '')::numeric, 35000) into v_s_y from app_settings where key = 'tier_starter_yearly';

  select coalesce(nullif(value, '')::numeric, 6500) into v_g_m from app_settings where key = 'tier_growth_monthly';
  select coalesce(nullif(value, '')::numeric, 35000) into v_g_6 from app_settings where key = 'tier_growth_six_months';
  select coalesce(nullif(value, '')::numeric, 65000) into v_g_y from app_settings where key = 'tier_growth_yearly';

  select coalesce(nullif(value, '')::numeric, 12000) into v_p_m from app_settings where key = 'tier_pro_monthly';
  select coalesce(nullif(value, '')::numeric, 65000) into v_p_6 from app_settings where key = 'tier_pro_six_months';
  select coalesce(nullif(value, '')::numeric, 120000) into v_p_y from app_settings where key = 'tier_pro_yearly';

  return jsonb_build_object(
    'currency', coalesce(v_currency, 'PKR'),
    'monthly', coalesce(v_g_m, 6500),
    'six_months', coalesce(v_g_6, 35000),
    'yearly', coalesce(v_g_y, 65000),
    'tiers', jsonb_build_object(
      'starter', jsonb_build_object('monthly', coalesce(v_s_m, 3500), 'six_months', coalesce(v_s_6, 19000), 'yearly', coalesce(v_s_y, 35000)),
      'growth',  jsonb_build_object('monthly', coalesce(v_g_m, 6500), 'six_months', coalesce(v_g_6, 35000), 'yearly', coalesce(v_g_y, 65000)),
      'pro',     jsonb_build_object('monthly', coalesce(v_p_m, 12000), 'six_months', coalesce(v_p_6, 65000), 'yearly', coalesce(v_p_y, 120000))
    )
  );
end;
$$;
revoke all on function get_subscription_price_info() from public;
grant execute on function get_subscription_price_info() to authenticated;

create or replace function ensure_restaurant_plan_access(
  p_restaurant_id text,
  p_restaurant_name text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  p restaurant_plans%rowtype;
  v_now timestamptz := now();
  v_due timestamptz;
  v_grace_days int := 10;
  v_tier text;
begin
  select * into p
  from restaurant_plans
  where restaurant_id = lower(trim(p_restaurant_id))
  for update;

  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;

  select greatest(coalesce(nullif(value, '')::int, 10), 0)
  into v_grace_days
  from app_settings where key = 'default_grace_days';

  -- Trial & Complimentary unlock full Pro features ("reverse trial").
  v_tier := case
    when p.plan_status in ('trial', 'complimentary') then 'pro'
    when lower(coalesce(p.plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(p.plan_tier)
    else 'growth'
  end;

  if p.plan_status = 'complimentary' then
    return jsonb_build_object(
      'access', 'ok',
      'status', 'complimentary',
      'plan_tier', 'pro',
      'stored_tier', coalesce(p.plan_tier, 'pro'),
      'payment_due', false,
      'activation_required', p.activation_required
    );
  end if;

  if p.plan_status in ('suspended', 'sold_out', 'expired') then
    raise exception 'PLAN_SOLD_OUT';
  end if;

  if p.plan_status = 'trial' then v_due := p.trial_ends_at; else v_due := p.paid_until; end if;

  if v_due is not null and v_due > v_now then
    return jsonb_build_object(
      'access', 'ok',
      'status', p.plan_status,
      'plan_tier', v_tier,
      'stored_tier', coalesce(p.plan_tier, 'growth'),
      'payment_due', false,
      'due_at', v_due,
      'billing_cycle', coalesce(p.billing_cycle, 'month'),
      'activation_required', p.activation_required
    );
  end if;

  if p.grace_ends_at is null then
    update restaurant_plans
    set plan_status = 'overdue',
        grace_ends_at = coalesce(v_due, v_now) + make_interval(days => v_grace_days),
        updated_at = v_now
    where restaurant_id = p.restaurant_id
    returning * into p;
  else
    update restaurant_plans
    set plan_status = 'overdue', updated_at = v_now
    where restaurant_id = p.restaurant_id and plan_status <> 'overdue'
    returning * into p;
  end if;

  if p.grace_ends_at is not null and p.grace_ends_at > v_now then
    return jsonb_build_object(
      'access', 'grace',
      'status', 'overdue',
      'plan_tier', v_tier,
      'stored_tier', coalesce(p.plan_tier, 'growth'),
      'payment_due', true,
      'due_at', v_due,
      'grace_ends_at', p.grace_ends_at,
      'billing_cycle', coalesce(p.billing_cycle, 'month'),
      'activation_required', p.activation_required
    );
  end if;

  update restaurant_plans
  set plan_status = 'sold_out', sold_out_at = coalesce(sold_out_at, v_now), updated_at = v_now
  where restaurant_id = p.restaurant_id;
  raise exception 'PLAN_SOLD_OUT';
end;
$$;
revoke all on function ensure_restaurant_plan_access(text, text) from public;
grant execute on function ensure_restaurant_plan_access(text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 5. FIXED staff_login() — copies photo_url, badge, stock_quantity,
--    translations, AND Costing/Inventory data across shifts!
-- ----------------------------------------------------------------------------
create or replace function staff_login(
  p_restaurant_name text,
  p_pin text,
  p_activation_code text default '',
  p_tab_secret text default '',
  p_silent boolean default false,
  p_device_token text default ''
) returns jsonb
language plpgsql security definer set search_path = public, extensions, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_restaurant_id text;
  v_active sessions%rowtype;
  v_old sessions%rowtype;
  v_new sessions%rowtype;
  v_access staff_access%rowtype;
  v_code activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
  v_plan_json jsonb;
  v_pay jsonb;
  v_now timestamptz := now();
  v_device_hash text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                             then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(coalesce(p_pin, ''))) > 32 then raise exception 'INVALID_PIN'; end if;
  if length(v_slug) < 2 or length(v_slug) > 80 then raise exception 'INVALID_RESTAURANT'; end if;
  if length(trim(coalesce(p_tab_secret, ''))) < 16 then raise exception 'Tab session missing'; end if;

  -- 1) Plan lookup: exact id first, then normalised name.
  select * into v_plan from restaurant_plans where restaurant_id = v_slug;
  if not found then
    select * into v_plan from restaurant_plans
    where btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-') = v_slug
    order by created_at desc
    limit 1;
  end if;
  if not found then raise exception 'RESTAURANT_NOT_PROVISIONED'; end if;
  v_restaurant_id := v_plan.restaurant_id;

  v_plan_json := ensure_restaurant_plan_access(v_restaurant_id, p_restaurant_name);
  select * into v_plan from restaurant_plans where restaurant_id = v_restaurant_id;
  v_pay := list_active_payment_accounts();

  -- 1b) Self-registered restaurant on a NEW device: recovery code is required.
  if v_plan.registered_via = 'self' and v_plan.activation_required = false
     and (v_device_hash is null or v_plan.device_hash is distinct from v_device_hash) then
    if v_plan.recovery_hash is null
       or encode(digest(upper(trim(coalesce(p_activation_code, ''))), 'sha256'), 'hex') <> v_plan.recovery_hash then
      raise exception 'NEW_DEVICE_RECOVERY_CODE_REQUIRED';
    end if;
  end if;

  -- 2) A session is already live for this restaurant: PIN + resume or takeover rule.
  select * into v_active from sessions
  where restaurant_id = v_restaurant_id and is_active = true
  order by created_at desc limit 1 for update;
  if found then
    if v_active.pin_hash is null or crypt(p_pin, v_active.pin_hash) <> v_active.pin_hash then raise exception 'INVALID_PIN'; end if;
    select * into v_access from staff_access where session_id = v_active.id;
    if found and v_access.user_id = v_uid and v_access.tab_secret = p_tab_secret then
      update staff_access set last_seen_at = v_now where session_id = v_active.id;
      update sessions set last_seen_at = v_now where id = v_active.id;
      if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
      return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
    end if;
    if p_silent then return jsonb_build_object('ok', false, 'code', 'SILENT_RESUME_FAILED'); end if;
    if found and v_access.last_seen_at > v_now - interval '45 seconds' then raise exception 'RESTAURANT_ALREADY_ACTIVE'; end if;
    update staff_access set user_id = v_uid, tab_secret = p_tab_secret, last_seen_at = v_now where session_id = v_active.id;
    if not found then insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_active.id, v_uid, p_tab_secret, v_now); end if;
    update sessions set last_seen_at = v_now where id = v_active.id;
    select * into v_active from sessions where id = v_active.id;
    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_active) - 'pin_hash', 'resumed', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 3) Earlier shift existed: new shift with the same PIN (no code needed).
  select * into v_old from sessions where restaurant_id = v_restaurant_id order by created_at desc limit 1;
  if found then
    if v_old.pin_hash is null or crypt(p_pin, v_old.pin_hash) <> v_old.pin_hash then raise exception 'INVALID_PIN'; end if;
    insert into sessions(
      restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
      shift_started_at, last_seen_at, logo_url, theme, tax_percent, tax_label
    ) values(
      v_restaurant_id, v_plan.restaurant_name, v_old.pin_hash,
      coalesce(nullif(trim(v_old.qr_secret), ''), encode(gen_random_bytes(16), 'hex')),
      coalesce(nullif(trim(v_old.rider_secret), ''), encode(gen_random_bytes(24), 'hex')),
      true, v_now, v_now, v_old.logo_url, coalesce(v_old.theme, '{}'::jsonb),
      coalesce(v_old.tax_percent, 0), coalesce(nullif(v_old.tax_label, ''), 'Tax')
    ) returning * into v_new;

    insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

    -- Copy menu_items using the real schema columns (photo_url, badge, stock_quantity, translations).
    insert into menu_items(session_id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, translations)
      select v_new.id, category, name, price, photo_url, badge, is_available, sort_order, stock_quantity, coalesce(translations, '{}'::jsonb)
      from menu_items where session_id = v_old.id;

    begin
      insert into delivery_areas(session_id, name, charge)
        select v_new.id, name, charge from delivery_areas where session_id = v_old.id;
    exception when others then null;
    end;

    begin
      insert into deals(session_id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order)
        select v_new.id, name, description, price, original_price, photo_url, is_active, valid_from, valid_until, mood_tags, sort_order
        from deals where session_id = v_old.id;
    exception when others then null;
    end;

    -- Carry over Costing & Inventory (raw_materials, overheads, recipes) across shifts.
    begin
      insert into raw_materials(session_id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes)
        select v_new.id, name, unit, current_stock, avg_cost_per_unit, last_purchase_price, min_stock_alert, is_active, notes
        from raw_materials where session_id = v_old.id
        on conflict do nothing;

      insert into overheads(session_id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active)
        select v_new.id, name, monthly_amount, allocation_method, expected_monthly_plates, is_active
        from overheads where session_id = v_old.id;

      insert into recipes(menu_item_id, raw_material_id, quantity)
        select m_new.id, rm_new.id, r.quantity
        from recipes r
        join menu_items m_old on m_old.id = r.menu_item_id and m_old.session_id = v_old.id
        join menu_items m_new on m_new.session_id = v_new.id and m_new.category = m_old.category and m_new.name = m_old.name
        join raw_materials rm_old on rm_old.id = r.raw_material_id and rm_old.session_id = v_old.id
        join raw_materials rm_new on rm_new.session_id = v_new.id and lower(rm_new.name) = lower(rm_old.name)
        on conflict do nothing;
    exception when others then null;
    end;

    if v_device_hash is not null then update restaurant_plans set device_hash = v_device_hash where restaurant_id = v_restaurant_id; end if;
    return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_shift', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
  end if;

  -- 4) First ever login: activation code required.
  if length(trim(coalesce(p_activation_code, ''))) < 4 then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  select * into v_code from activation_codes
  where upper(trim(code)) = upper(trim(p_activation_code))
    and is_used = false
    and coalesce(is_revoked, false) = false
    and (restaurant_id is null or restaurant_id = v_restaurant_id)
  for update;
  if not found then raise exception 'INVALID_ACTIVATION_CODE'; end if;
  if v_plan.initial_pin_hash is null or crypt(p_pin, v_plan.initial_pin_hash) <> v_plan.initial_pin_hash then raise exception 'INVALID_PIN'; end if;

  insert into sessions(
    restaurant_id, restaurant_name, pin_hash, qr_secret, rider_secret, is_active,
    shift_started_at, last_seen_at, tax_percent, tax_label
  ) values(
    v_restaurant_id, v_plan.restaurant_name, v_plan.initial_pin_hash,
    encode(gen_random_bytes(16), 'hex'), encode(gen_random_bytes(24), 'hex'),
    true, v_now, v_now, 0, 'Tax'
  ) returning * into v_new;

  update activation_codes set is_used = true, used_by = v_restaurant_id, used_at = v_now where id = v_code.id;

  update restaurant_plans
  set activation_required = false, initial_pin_hash = null, device_hash = coalesce(v_device_hash, device_hash), updated_at = v_now
  where restaurant_id = v_restaurant_id;

  insert into staff_access(session_id, user_id, tab_secret, last_seen_at) values(v_new.id, v_uid, p_tab_secret, v_now);

  return jsonb_build_object('ok', true, 'session', to_jsonb(v_new) - 'pin_hash', 'new_restaurant', true, 'plan', v_plan_json, 'payment_accounts', v_pay);
exception when unique_violation then
  raise exception 'RESTAURANT_ALREADY_ACTIVE';
end;
$$;
revoke all on function staff_login(text, text, text, text, boolean, text) from public;
grant execute on function staff_login(text, text, text, text, boolean, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 6. PERSISTENT CUSTOMER ORDER TRACKING ACROSS TAB CLOSES
-- ----------------------------------------------------------------------------
create or replace function customer_bind_order_token(
  p_session_id uuid,
  p_table_id text,
  p_order_id uuid,
  p_customer_token text
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_tok text := trim(coalesce(p_customer_token, ''));
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(v_tok) < 16 or length(v_tok) > 128 then raise exception 'INVALID_TOKEN'; end if;

  update orders
  set customer_token = v_tok
  where id = p_order_id
    and session_id = p_session_id
    and table_id = trim(p_table_id)
    and customer_user_id = v_uid
    and (customer_token is null or customer_token = v_tok);

  return jsonb_build_object('ok', found);
end;
$$;
revoke all on function customer_bind_order_token(uuid, text, uuid, text) from public;
grant execute on function customer_bind_order_token(uuid, text, uuid, text) to authenticated;

create or replace function customer_lookup_orders(
  p_session_id uuid,
  p_table_id text,
  p_order_ids uuid[],
  p_customer_token text
) returns setof orders
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_tok text := trim(coalesce(p_customer_token, ''));
begin
  if v_uid is null then return; end if;
  if length(v_tok) < 16 then return; end if;
  if not exists (
    select 1 from customer_access
    where session_id = p_session_id
      and table_id = trim(p_table_id)
      and user_id = v_uid
  ) then
    return;
  end if;

  return query
  select *
  from orders o
  where o.session_id = p_session_id
    and o.table_id = trim(p_table_id)
    and o.id = any(coalesce(p_order_ids, array[]::uuid[]))
    and (o.customer_user_id = v_uid or o.customer_token = v_tok)
    and o.status not in ('served', 'cancelled')
  order by o.created_at desc
  limit 10;
end;
$$;
revoke all on function customer_lookup_orders(uuid, text, uuid[], text) from public;
grant execute on function customer_lookup_orders(uuid, text, uuid[], text) to authenticated;

-- ----------------------------------------------------------------------------
-- 7. TIER-AWARE SUBSCRIPTION PAYMENT SUBMISSION & ADMIN APPROVAL
-- ----------------------------------------------------------------------------
drop function if exists submit_subscription_payment(uuid, text, numeric, text, text, timestamptz, text, text, uuid, boolean);

create or replace function submit_subscription_payment(
  p_session_id uuid,
  p_tab_secret text,
  p_amount numeric,
  p_method text default null,
  p_transaction_id text default null,
  p_payment_date timestamptz default null,
  p_proof_url text default null,
  p_billing_cycle text default null,
  p_payment_account_id uuid default null,
  p_confirmed boolean default false,
  p_plan_tier text default 'growth'
) returns jsonb
language plpgsql security definer set search_path = public, extensions, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_session sessions%rowtype;
  v_access staff_access%rowtype;
  v_req subscription_payment_requests%rowtype;
  v_cycle text;
  v_tier text;
  v_expected numeric;
  v_currency text;
  v_account payment_accounts%rowtype;
  v_txn text := lower(trim(coalesce(p_transaction_id, '')));
  v_prices jsonb;
begin
  if v_uid is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_tab_secret, ''))) < 16 then raise exception 'Tab session missing'; end if;
  if length(v_txn) < 4 then raise exception 'INVALID_TRANSACTION_REFERENCE'; end if;
  if p_payment_account_id is null then raise exception 'PAYMENT_ACCOUNT_REQUIRED'; end if;
  if coalesce(p_confirmed, false) is not true then raise exception 'PAYMENT_CONFIRMATION_REQUIRED'; end if;

  perform pg_advisory_xact_lock(hashtext(v_txn));

  select * into v_session from sessions where id = p_session_id and is_active = true;
  if not found then raise exception 'SESSION_NOT_FOUND'; end if;
  select * into v_access from staff_access where session_id = p_session_id and user_id = v_uid and tab_secret = p_tab_secret;
  if not found then raise exception 'NOT_AUTHORIZED'; end if;

  select * into v_account from payment_accounts where id = p_payment_account_id and is_active = true;
  if not found then raise exception 'PAYMENT_ACCOUNT_NOT_FOUND'; end if;

  if exists(
    select 1 from subscription_payment_requests
    where lower(trim(coalesce(transaction_id, ''))) = v_txn
      and status in ('pending', 'approved')
  ) or exists(
    select 1 from payment_records
    where lower(trim(coalesce(reference_note, ''))) = v_txn
  ) then
    raise exception 'DUPLICATE_TRANSACTION_REFERENCE';
  end if;

  if exists(select 1 from subscription_payment_requests where restaurant_id = v_session.restaurant_id and status = 'pending') then
    raise exception 'PENDING_REQUEST_EXISTS';
  end if;

  v_cycle := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;

  v_tier := lower(coalesce(nullif(trim(p_plan_tier), ''), 'growth'));
  if v_tier not in ('starter', 'growth', 'pro') then raise exception 'INVALID_PLAN_TIER'; end if;

  v_prices := get_subscription_price_info();
  v_currency := coalesce(v_prices->>'currency', 'PKR');
  v_expected := (v_prices->'tiers'->v_tier->>
    case when v_cycle = 'year' then 'yearly' when v_cycle = 'six_months' then 'six_months' else 'monthly' end
  )::numeric;

  if v_expected is null or abs(coalesce(p_amount, 0) - v_expected) > 0.01 then
    raise exception 'INVALID_AMOUNT';
  end if;

  insert into subscription_payment_requests(
    restaurant_id, amount, currency, method, transaction_id, payment_date, proof_url, status,
    billing_cycle, created_by_session, payment_account_id, customer_confirmed, price_locked, currency_locked, plan_tier
  ) values(
    v_session.restaurant_id, v_expected, v_currency,
    coalesce(nullif(trim(v_account.label), ''), nullif(trim(p_method), ''), 'Payment'),
    nullif(trim(p_transaction_id), ''), coalesce(p_payment_date, now()), nullif(trim(p_proof_url), ''),
    'pending', v_cycle, p_session_id, v_account.id, true, v_expected, v_currency, v_tier
  ) returning * into v_req;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('subscription_payment_submitted', v_session.restaurant_id, 'success', jsonb_build_object(
    'request_id', v_req.id, 'amount', v_expected, 'cycle', v_cycle, 'plan_tier', v_tier,
    'transaction_id', v_req.transaction_id, 'payment_account_id', v_account.id
  ));

  return jsonb_build_object('ok', true, 'status', 'pending', 'request', to_jsonb(v_req));
end;
$$;
revoke all on function submit_subscription_payment(uuid, text, numeric, text, text, timestamptz, text, text, uuid, boolean, text) from public;
grant execute on function submit_subscription_payment(uuid, text, numeric, text, text, timestamptz, text, text, uuid, boolean, text) to authenticated;

create or replace function admin_list_payment_requests(p_admin_key text, p_status text default null)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  perform _admin_assert(p_admin_key);
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id, 'restaurant_id', r.restaurant_id, 'restaurant_name', coalesce(s.restaurant_name, r.restaurant_id),
      'amount', r.amount, 'currency', r.currency, 'method', r.method, 'transaction_id', r.transaction_id,
      'payment_date', r.payment_date, 'proof_url', r.proof_url, 'status', r.status, 'admin_note', r.admin_note,
      'billing_cycle', r.billing_cycle, 'plan_tier', coalesce(r.plan_tier, 'growth'),
      'created_at', r.created_at, 'reviewed_at', r.reviewed_at,
      'payment_account_id', r.payment_account_id, 'customer_confirmed', r.customer_confirmed,
      'price_locked', r.price_locked, 'currency_locked', r.currency_locked,
      'bank_name', pa.bank_name, 'account_title', pa.account_title
    ) order by r.created_at desc), '[]'::jsonb)
    from subscription_payment_requests r
    left join lateral(
      select restaurant_name
      from sessions
      where restaurant_id = r.restaurant_id
      order by shift_started_at desc nulls last
      limit 1
    ) s on true
    left join payment_accounts pa on pa.id = r.payment_account_id
    where p_status is null or r.status = p_status
  );
end;
$$;
revoke all on function admin_list_payment_requests(text, text) from public;
grant execute on function admin_list_payment_requests(text, text) to authenticated;

create or replace function admin_review_payment_request(
  p_admin_key text,
  p_request_id uuid,
  p_action text,
  p_admin_note text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_req subscription_payment_requests%rowtype;
  v_now timestamptz := now();
  v_days int;
  v_cycle text;
  v_tier text;
  v_payment payment_records%rowtype;
  v_txn text;
begin
  perform _admin_assert(p_admin_key);
  if p_action not in ('approve', 'reject') then raise exception 'INVALID_ACTION'; end if;

  select * into v_req from subscription_payment_requests where id = p_request_id for update;
  if not found then raise exception 'REQUEST_NOT_FOUND'; end if;
  if v_req.status <> 'pending' then raise exception 'REQUEST_ALREADY_REVIEWED'; end if;

  if p_action = 'reject' then
    update subscription_payment_requests
    set status = 'rejected', admin_note = nullif(trim(p_admin_note), ''), reviewed_at = v_now
    where id = p_request_id returning * into v_req;
    insert into admin_audit_log(action_type, restaurant_id, result, details)
    values('subscription_payment_rejected', v_req.restaurant_id, 'success', jsonb_build_object('request_id', p_request_id, 'note', p_admin_note));
    return jsonb_build_object('ok', true, 'status', 'rejected', 'request', to_jsonb(v_req));
  end if;

  if length(trim(coalesce(v_req.transaction_id, ''))) < 4 then raise exception 'INVALID_TRANSACTION_REFERENCE'; end if;
  if v_req.customer_confirmed is not true then raise exception 'PAYMENT_CONFIRMATION_REQUIRED'; end if;

  v_txn := lower(trim(v_req.transaction_id));
  perform pg_advisory_xact_lock(hashtext(v_txn));

  if exists(
    select 1 from payment_records
    where lower(trim(coalesce(reference_note, ''))) = v_txn
  ) or exists(
    select 1 from subscription_payment_requests
    where id <> v_req.id
      and lower(trim(coalesce(transaction_id, ''))) = v_txn
      and status in ('pending', 'approved')
  ) then
    raise exception 'DUPLICATE_TRANSACTION_REFERENCE';
  end if;

  if coalesce(v_req.price_locked, v_req.amount) <= 0 then raise exception 'INVALID_REQUEST_AMOUNT'; end if;
  v_cycle := coalesce(nullif(trim(v_req.billing_cycle), ''), 'month');
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;
  v_days := case when v_cycle = 'year' then 365 when v_cycle = 'six_months' then 180 else 30 end;
  v_tier := case when lower(coalesce(v_req.plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(v_req.plan_tier) else 'growth' end;

  insert into payment_records(restaurant_id, amount, currency, method, reference_note, admin_note, payment_date, payment_source, plan_tier)
  values(
    v_req.restaurant_id,
    coalesce(v_req.price_locked, v_req.amount),
    coalesce(v_req.currency_locked, v_req.currency, 'PKR'),
    v_req.method,
    v_req.transaction_id,
    coalesce(nullif(trim(p_admin_note), ''), 'Payment verified by Admin'),
    coalesce(v_req.payment_date, v_now),
    'manual_transfer_verified',
    v_tier
  ) returning * into v_payment;

  update restaurant_plans set
    plan_status = 'active',
    plan_tier = v_tier,
    billing_cycle = v_cycle,
    paid_until = greatest(coalesce(paid_until, v_now), v_now) + make_interval(days => v_days),
    trial_ends_at = null,
    grace_ends_at = null,
    sold_out_at = null,
    updated_at = v_now
  where restaurant_id = v_req.restaurant_id;

  update subscription_payment_requests
  set status = 'approved', admin_note = nullif(trim(p_admin_note), ''), reviewed_at = v_now
  where id = p_request_id returning * into v_req;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('subscription_payment_approved', v_req.restaurant_id, 'success', jsonb_build_object(
    'request_id', p_request_id, 'payment_id', v_payment.id, 'amount', v_payment.amount,
    'days', v_days, 'cycle', v_cycle, 'plan_tier', v_tier, 'transaction_id', v_req.transaction_id
  ));

  return jsonb_build_object('ok', true, 'status', 'approved', 'request', to_jsonb(v_req), 'payment', to_jsonb(v_payment));
end;
$$;
revoke all on function admin_review_payment_request(text, uuid, text, text) from public;
grant execute on function admin_review_payment_request(text, uuid, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. ADMIN LIST, CREATE & UPDATE PLAN (WITH plan_tier SUPPORT)
-- ----------------------------------------------------------------------------
create or replace function admin_list_restaurants(p_admin_key text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_grace_days int := 10;
begin
  perform _admin_assert(p_admin_key);
  select greatest(coalesce(nullif(value, '')::int, 10), 0)
  into v_grace_days from app_settings where key = 'default_grace_days';

  update restaurant_plans p set
    plan_status = case
      when plan_status = 'complimentary' then plan_status
      when plan_status in ('sold_out', 'expired') then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
       and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)) < now() then 'sold_out'
      when coalesce(paid_until, trial_ends_at) is not null
       and coalesce(paid_until, trial_ends_at) < now() then 'overdue'
      else plan_status end,
    grace_ends_at = case
      when plan_status = 'complimentary' then grace_ends_at
      when coalesce(paid_until, trial_ends_at) < now() and grace_ends_at is null
        then coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)
      else grace_ends_at end,
    sold_out_at = case
      when plan_status not in ('sold_out', 'expired', 'complimentary')
       and coalesce(grace_ends_at, coalesce(paid_until, trial_ends_at) + make_interval(days => v_grace_days)) < now()
       and coalesce(paid_until, trial_ends_at) < now() then coalesce(sold_out_at, now())
      else sold_out_at end,
    updated_at = now()
  where plan_status <> 'complimentary';

  return (
    select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.activated_at desc), '[]'::jsonb)
    from (
      select
        p.restaurant_id,
        p.restaurant_name,
        p.plan_status,
        coalesce(p.plan_tier, 'growth') as plan_tier,
        p.trial_ends_at,
        p.paid_until,
        p.activated_at,
        p.notes,
        p.updated_at,
        p.billing_cycle,
        p.grace_ends_at,
        p.sold_out_at,
        p.activation_required,
        p.archived_at,
        p.contact_name,
        p.contact_phone,
        p.contact_email,
        p.address,
        p.city,
        (select count(*)::int from sessions s where s.restaurant_id = p.restaurant_id) as session_count,
        (select count(*)::int from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as order_count,
        (select coalesce(sum(o.total), 0)::numeric from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as lifetime_revenue,
        (select max(o.created_at) from orders o join sessions s on s.id = o.session_id where s.restaurant_id = p.restaurant_id) as last_activity,
        (select coalesce(sum(pr.amount), 0)::numeric from payment_records pr where pr.restaurant_id = p.restaurant_id) as payments_total
      from restaurant_plans p
    ) t
  );
end;
$$;
revoke all on function admin_list_restaurants(text) from public;
grant execute on function admin_list_restaurants(text) to authenticated;

drop function if exists admin_update_plan(text, text, text, int, text, text);
create or replace function admin_update_plan(
  p_admin_key text,
  p_restaurant_id text,
  p_action text,
  p_days int default 30,
  p_notes text default null,
  p_billing_cycle text default null,
  p_plan_tier text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_id text := lower(trim(p_restaurant_id));
  v_now timestamptz := now();
  v_days int := greatest(coalesce(p_days, 30), 1);
  v_cycle text := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  v_tier text := lower(nullif(trim(coalesce(p_plan_tier, '')), ''));
  v_row restaurant_plans%rowtype;
begin
  perform _admin_assert(p_admin_key);
  select * into v_row from restaurant_plans where restaurant_id = v_id for update;
  if not found then raise exception 'RESTAURANT_NOT_FOUND'; end if;

  if v_tier is not null and v_tier not in ('starter', 'growth', 'pro') then
    raise exception 'INVALID_PLAN_TIER';
  end if;

  if p_action = 'mark_paid' then
    if v_cycle = 'year' then v_days := greatest(v_days, 365); end if;
    if v_cycle = 'six_months' then v_days := greatest(v_days, 180); end if;
    update restaurant_plans set
      plan_status = 'active',
      plan_tier = coalesce(v_tier, plan_tier, 'growth'),
      billing_cycle = v_cycle,
      paid_until = greatest(coalesce(paid_until, v_now), v_now) + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'extend_trial' then
    update restaurant_plans set
      plan_status = 'trial',
      trial_ends_at = greatest(coalesce(trial_ends_at, v_now), v_now) + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'complimentary' then
    update restaurant_plans set
      plan_status = 'complimentary',
      plan_tier = 'pro',
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action = 'set_tier' then
    if v_tier is null then raise exception 'INVALID_PLAN_TIER'; end if;
    update restaurant_plans set plan_tier = v_tier, updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'suspend' then
    update restaurant_plans set plan_status = 'suspended', updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'reactivate' then
    update restaurant_plans set
      plan_status = 'active',
      plan_tier = coalesce(v_tier, plan_tier, 'growth'),
      billing_cycle = coalesce(nullif(v_cycle, ''), 'month'),
      paid_until = v_now + make_interval(days => v_days),
      grace_ends_at = null, sold_out_at = null, updated_at = v_now
    where restaurant_id = v_id;
  elsif p_action in ('expire', 'sold_out') then
    update restaurant_plans set plan_status = 'sold_out', sold_out_at = coalesce(sold_out_at, v_now), updated_at = v_now where restaurant_id = v_id;
  elsif p_action = 'set_notes' then
    update restaurant_plans set notes = p_notes, updated_at = v_now where restaurant_id = v_id;
  else
    raise exception 'INVALID_ACTION';
  end if;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('plan_' || p_action, v_id, 'success', jsonb_build_object('days', v_days, 'cycle', v_cycle, 'tier', v_tier));
  return (select to_jsonb(p) - 'initial_pin_hash' from restaurant_plans p where restaurant_id = v_id);
end;
$$;
revoke all on function admin_update_plan(text, text, text, int, text, text, text) from public;
grant execute on function admin_update_plan(text, text, text, int, text, text, text) to authenticated;

drop function if exists admin_create_restaurant(text, text, text, text, int, text, text, text, text, text, text, text, text);
create or replace function admin_create_restaurant(
  p_admin_key text,
  p_restaurant_name text,
  p_pin text,
  p_plan_status text default 'trial',
  p_days int default 30,
  p_billing_cycle text default 'month',
  p_notes text default null,
  p_activation_code text default '',
  p_contact_name text default null,
  p_contact_phone text default null,
  p_contact_email text default null,
  p_address text default null,
  p_city text default null,
  p_plan_tier text default 'growth'
) returns jsonb
language plpgsql security definer set search_path = public, extensions, pg_temp
as $$
declare
  v_name text := trim(coalesce(p_restaurant_name, ''));
  v_id text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_status text := coalesce(nullif(trim(p_plan_status), ''), 'trial');
  v_cycle text := coalesce(nullif(trim(p_billing_cycle), ''), 'month');
  v_tier text := lower(coalesce(nullif(trim(p_plan_tier), ''), 'growth'));
  v_days int := greatest(coalesce(p_days, 30), 1);
  v_now timestamptz := now();
  v_code text := upper(trim(coalesce(p_activation_code, '')));
  v_code_row activation_codes%rowtype;
  v_plan restaurant_plans%rowtype;
begin
  perform _admin_assert(p_admin_key);

  if length(v_name) < 2 or length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(p_pin)) > 32 then raise exception 'INVALID_PIN'; end if;
  if v_status not in ('trial', 'active', 'complimentary') then raise exception 'INVALID_PLAN_STATUS'; end if;
  if v_cycle not in ('month', 'six_months', 'year') then raise exception 'INVALID_BILLING_CYCLE'; end if;
  if v_tier not in ('starter', 'growth', 'pro') then raise exception 'INVALID_PLAN_TIER'; end if;
  if length(coalesce(p_contact_name, '')) > 120 or length(coalesce(p_contact_phone, '')) > 30
     or length(coalesce(p_contact_email, '')) > 160 or length(coalesce(p_address, '')) > 300
     or length(coalesce(p_city, '')) > 80 then
    raise exception 'FIELD_TOO_LONG';
  end if;
  if v_cycle = 'six_months' and v_status = 'active' then v_days := greatest(v_days, 180); end if;
  if v_cycle = 'year' and v_status = 'active' then v_days := greatest(v_days, 365); end if;

  if exists(select 1 from restaurant_plans where restaurant_id = v_id) then
    raise exception 'RESTAURANT_EXISTS';
  end if;

  if v_code = '' then
    loop
      v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 8));
      exit when not exists(select 1 from activation_codes where code = v_code);
    end loop;
    insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
    values(v_code, false, false, v_id, v_now);
  else
    select * into v_code_row from activation_codes where upper(trim(code)) = v_code for update;
    if not found then raise exception 'ACTIVATION_CODE_NOT_FOUND'; end if;
    if v_code_row.is_used or v_code_row.is_revoked then raise exception 'ACTIVATION_CODE_UNAVAILABLE'; end if;
    if v_code_row.restaurant_id is not null and v_code_row.restaurant_id <> v_id then
      raise exception 'ACTIVATION_CODE_ASSIGNED';
    end if;
    update activation_codes set restaurant_id = v_id, assigned_at = v_now where id = v_code_row.id;
  end if;

  insert into restaurant_plans(
    restaurant_id, restaurant_name, plan_status, plan_tier, trial_ends_at, paid_until,
    billing_cycle, activated_at, notes, activation_required, initial_pin_hash,
    contact_name, contact_phone, contact_email, address, city
  ) values(
    v_id, v_name, v_status, v_tier,
    case when v_status = 'trial' then v_now + make_interval(days => v_days) else null end,
    case when v_status = 'active' then v_now + make_interval(days => v_days) else null end,
    v_cycle, v_now, nullif(trim(coalesce(p_notes, '')), ''), true,
    crypt(trim(p_pin), gen_salt('bf', 10)),
    nullif(trim(coalesce(p_contact_name, '')), ''),
    nullif(trim(coalesce(p_contact_phone, '')), ''),
    nullif(trim(coalesce(p_contact_email, '')), ''),
    nullif(trim(coalesce(p_address, '')), ''),
    nullif(trim(coalesce(p_city, '')), '')
  ) returning * into v_plan;

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('create_restaurant', v_id, 'success', jsonb_build_object(
    'name', v_name, 'plan', v_status, 'plan_tier', v_tier, 'billing_cycle', v_cycle, 'activation_code', v_code
  ));

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'restaurant_name', v_name,
    'activation_code', v_code,
    'activation_required', true,
    'plan', to_jsonb(v_plan) - 'initial_pin_hash'
  );
exception when unique_violation then
  raise exception 'RESTAURANT_EXISTS';
end;
$$;
revoke all on function admin_create_restaurant(text, text, text, text, int, text, text, text, text, text, text, text, text, text) from public;
grant execute on function admin_create_restaurant(text, text, text, text, int, text, text, text, text, text, text, text, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 9. SELF-REGISTRATION WITH REQUESTED TIER NOTE
-- ----------------------------------------------------------------------------
drop function if exists self_register_restaurant(text, text, text, text, text, text);
create or replace function self_register_restaurant(
  p_name text,
  p_pin text,
  p_phone text,
  p_plan text default 'trial',
  p_city text default null,
  p_device_token text default '',
  p_plan_tier text default 'growth'
) returns jsonb
language plpgsql security definer set search_path = public, extensions, pg_temp
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_id text := btrim(lower(regexp_replace(trim(coalesce(p_name, '')), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_phone text := normalize_phone(p_phone);
  v_kind text := case when p_plan = 'paid' then 'paid' else 'trial' end;
  v_tier text := case when lower(coalesce(p_plan_tier, 'growth')) in ('starter', 'growth', 'pro') then lower(p_plan_tier) else 'growth' end;
  v_now timestamptz := now();
  v_trial_days int := 14;
  v_code text;
  v_recovery text;
  v_device text := case when length(trim(coalesce(p_device_token, ''))) >= 16
                        then encode(digest(trim(p_device_token), 'sha256'), 'hex') end;
  v_device_count int;
begin
  if length(v_name) < 2 or length(v_name) > 80 or length(v_id) < 2 then raise exception 'INVALID_NAME'; end if;
  if length(trim(coalesce(p_pin, ''))) < 4 or length(trim(p_pin)) > 6 then raise exception 'INVALID_PIN'; end if;
  if length(v_phone) < 10 or length(v_phone) > 15 then raise exception 'INVALID_PHONE'; end if;

  if exists(select 1 from restaurant_plans where restaurant_id = v_id) then raise exception 'RESTAURANT_EXISTS'; end if;
  if exists(select 1 from restaurant_plans where normalize_phone(contact_phone) = v_phone) then raise exception 'PHONE_ALREADY_REGISTERED'; end if;
  if exists(
    select 1 from restaurant_plans
    where extensions.similarity(btrim(lower(regexp_replace(coalesce(restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-'), v_id) >= 0.6
  ) then raise exception 'NAME_TOO_SIMILAR'; end if;
  if v_device is not null then
    select count(*) into v_device_count from restaurant_plans where device_hash = v_device;
    if v_device_count >= 2 then raise exception 'DEVICE_LIMIT'; end if;
  end if;

  select greatest(coalesce(nullif(value, '')::int, 14), 1)
  into v_trial_days from app_settings where key = 'default_trial_days';

  v_code := 'TO-' || upper(substr(encode(gen_random_bytes(5), 'hex'), 1, 8));
  v_recovery := 'RC-' || upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 12));

  insert into restaurant_plans(
    restaurant_id, restaurant_name, plan_status, plan_tier, trial_ends_at, billing_cycle, activated_at,
    activation_required, initial_pin_hash, contact_phone, city, registered_via, recovery_hash,
    device_hash, notes
  ) values(
    v_id, v_name, 'trial', v_tier, v_now + make_interval(days => coalesce(v_trial_days, 14)), 'month', v_now,
    true, crypt(trim(p_pin), gen_salt('bf', 10)), trim(p_phone), nullif(trim(coalesce(p_city, '')), ''),
    'self', encode(digest(v_recovery, 'sha256'), 'hex'), v_device,
    case when v_kind = 'paid' then 'Paid tier selected (' || v_tier || '): complete payment via Subscription screen' end
  );

  insert into activation_codes(code, is_used, is_revoked, restaurant_id, assigned_at)
  values(v_code, false, false, v_id, v_now);

  insert into admin_audit_log(action_type, restaurant_id, result, details)
  values('self_register', v_id, 'success', jsonb_build_object('plan', v_kind, 'plan_tier', v_tier, 'phone_last4', right(v_phone, 4)));

  return jsonb_build_object(
    'ok', true,
    'restaurant_id', v_id,
    'restaurant_name', v_name,
    'plan', v_kind,
    'plan_tier', v_tier,
    'activation_code', v_code,
    'recovery_code', v_recovery
  );
exception when unique_violation then
  raise exception 'RESTAURANT_EXISTS';
end;
$$;
revoke all on function self_register_restaurant(text, text, text, text, text, text, text) from public;
grant execute on function self_register_restaurant(text, text, text, text, text, text, text) to anon, authenticated;

-- ============================================================================
-- END READY_TO_SELL_FINAL_PATCH.sql
-- ============================================================================
