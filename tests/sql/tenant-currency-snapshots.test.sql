\set ON_ERROR_STOP on

-- Disposable PostgreSQL 17 fixture. This is deliberately not production schema.
CREATE TABLE public.restaurant_plans (
  restaurant_id uuid PRIMARY KEY
);
CREATE TABLE public.sessions (
  id uuid PRIMARY KEY,
  restaurant_id uuid NOT NULL
);
CREATE TABLE public.orders (
  id uuid PRIMARY KEY,
  session_id uuid
);
CREATE TABLE public.order_payments (
  id uuid PRIMARY KEY,
  order_id uuid NOT NULL
);

-- Historical rows exist before the currency columns are introduced.
INSERT INTO public.restaurant_plans (restaurant_id)
VALUES ('10000000-0000-0000-0000-000000000001');
INSERT INTO public.sessions (id, restaurant_id)
VALUES ('20000000-0000-0000-0000-000000000001',
        '10000000-0000-0000-0000-000000000001');
INSERT INTO public.orders (id, session_id)
VALUES ('30000000-0000-0000-0000-000000000001',
        '20000000-0000-0000-0000-000000000001'),
       ('30000000-0000-0000-0000-000000000002', NULL);
INSERT INTO public.order_payments (id, order_id)
VALUES ('40000000-0000-0000-0000-000000000001',
        '30000000-0000-0000-0000-000000000001');

-- Apply the exact draft SQL, but only to this disposable database.
\ir ../../docs/drafts/20261224090000_tenant_currency_snapshots.sql.txt

DO $$
BEGIN
  IF (SELECT currency_code FROM public.restaurant_plans
      WHERE restaurant_id = '10000000-0000-0000-0000-000000000001') <> 'PKR' THEN
    RAISE EXCEPTION 'historical tenant default was not PKR';
  END IF;
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000001') <> 'PKR' THEN
    RAISE EXCEPTION 'historical linked order was not PKR';
  END IF;
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000002') <> 'PKR' THEN
    RAISE EXCEPTION 'orphan historical order was not preserved as PKR';
  END IF;
  IF (SELECT currency_code FROM public.order_payments
      WHERE id = '40000000-0000-0000-0000-000000000001') <> 'PKR' THEN
    RAISE EXCEPTION 'historical payment was not PKR';
  END IF;
END;
$$;

-- New tenant can use a different currency. Caller-supplied order currency is ignored.
INSERT INTO public.restaurant_plans (restaurant_id, currency_code, country_code, locale, time_zone)
VALUES ('10000000-0000-0000-0000-000000000002', 'USD', 'US', 'en-US', 'America/New_York');
INSERT INTO public.sessions (id, restaurant_id)
VALUES ('20000000-0000-0000-0000-000000000002',
        '10000000-0000-0000-0000-000000000002');
INSERT INTO public.orders (id, session_id, currency_code)
VALUES ('30000000-0000-0000-0000-000000000003',
        '20000000-0000-0000-0000-000000000002', 'EUR');

DO $$
BEGIN
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000003') <> 'USD' THEN
    RAISE EXCEPTION 'order did not snapshot tenant currency';
  END IF;
END;
$$;

-- Payment snapshots the linked order currency, not caller input.
INSERT INTO public.order_payments (id, order_id, currency_code)
VALUES ('40000000-0000-0000-0000-000000000002',
        '30000000-0000-0000-0000-000000000003', 'EUR');

DO $$
BEGIN
  IF (SELECT currency_code FROM public.order_payments
      WHERE id = '40000000-0000-0000-0000-000000000002') <> 'USD' THEN
    RAISE EXCEPTION 'payment did not snapshot order currency';
  END IF;
END;
$$;

-- Snapshot currency cannot be rewritten after insert.
UPDATE public.orders
SET currency_code = 'GBP'
WHERE id = '30000000-0000-0000-0000-000000000003';
UPDATE public.order_payments
SET currency_code = 'GBP'
WHERE id = '40000000-0000-0000-0000-000000000002';

DO $$
BEGIN
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000003') <> 'USD' THEN
    RAISE EXCEPTION 'order currency snapshot was mutable';
  END IF;
  IF (SELECT currency_code FROM public.order_payments
      WHERE id = '40000000-0000-0000-0000-000000000002') <> 'USD' THEN
    RAISE EXCEPTION 'payment currency snapshot was mutable';
  END IF;
END;
$$;

-- Changing tenant defaults affects only future orders, never existing snapshots.
UPDATE public.restaurant_plans
SET currency_code = 'GBP'
WHERE restaurant_id = '10000000-0000-0000-0000-000000000002';

INSERT INTO public.orders (id, session_id, currency_code)
VALUES ('30000000-0000-0000-0000-000000000005',
        '20000000-0000-0000-0000-000000000002', 'USD');
INSERT INTO public.order_payments (id, order_id, currency_code)
VALUES ('40000000-0000-0000-0000-000000000004',
        '30000000-0000-0000-0000-000000000005', 'USD');

DO $$
BEGIN
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000003') <> 'USD' THEN
    RAISE EXCEPTION 'tenant currency change rewrote an existing order';
  END IF;
  IF (SELECT currency_code FROM public.order_payments
      WHERE id = '40000000-0000-0000-0000-000000000002') <> 'USD' THEN
    RAISE EXCEPTION 'tenant currency change rewrote an existing payment';
  END IF;
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000005') <> 'GBP' THEN
    RAISE EXCEPTION 'new order did not use updated tenant currency';
  END IF;
  IF (SELECT currency_code FROM public.order_payments
      WHERE id = '40000000-0000-0000-0000-000000000004') <> 'GBP' THEN
    RAISE EXCEPTION 'new payment did not snapshot new order currency';
  END IF;
END;
$$;

-- Preserve the existing order/session reassignment behavior while keeping
-- the historical currency snapshot immutable. Payment linkage remains immutable.
UPDATE public.orders
SET session_id = '20000000-0000-0000-0000-000000000001',
    currency_code = 'EUR'
WHERE id = '30000000-0000-0000-0000-000000000003';

DO $
BEGIN
  IF (SELECT session_id FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000003')
      <> '20000000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'existing order/session reassignment behavior was blocked';
  END IF;
  IF (SELECT currency_code FROM public.orders
      WHERE id = '30000000-0000-0000-0000-000000000003') <> 'USD' THEN
    RAISE EXCEPTION 'order currency changed during session reassignment';
  END IF;
  BEGIN
    UPDATE public.order_payments
    SET order_id = '30000000-0000-0000-0000-000000000001'
    WHERE id = '40000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'payment order reassignment unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    IF SQLERRM <> 'ORDER_PAYMENT_ORDER_IMMUTABLE' THEN RAISE; END IF;
  END;
END;
$;

-- A new order without a valid tenant currency configuration must fail closed.
DO $$
BEGIN
  BEGIN
    INSERT INTO public.orders (id, session_id)
    VALUES ('30000000-0000-0000-0000-000000000004',
            '20000000-0000-0000-0000-000000000099');
    RAISE EXCEPTION 'missing tenant config unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23503' THEN
    IF SQLERRM <> 'TENANT_CURRENCY_CONFIG_NOT_FOUND' THEN RAISE; END IF;
  END;
END;
$$;

-- A payment without a linked order snapshot must fail closed.
DO $$
BEGIN
  BEGIN
    INSERT INTO public.order_payments (id, order_id)
    VALUES ('40000000-0000-0000-0000-000000000003',
            '30000000-0000-0000-0000-000000000099');
    RAISE EXCEPTION 'missing order snapshot unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23503' THEN
    IF SQLERRM <> 'ORDER_CURRENCY_SNAPSHOT_NOT_FOUND' THEN RAISE; END IF;
  END;
END;
$$;

-- Currency/country shape constraints reject malformed codes.
DO $$
BEGIN
  BEGIN
    UPDATE public.restaurant_plans SET currency_code = 'US'
    WHERE restaurant_id = '10000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'malformed currency unexpectedly accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    UPDATE public.restaurant_plans SET country_code = 'USA'
    WHERE restaurant_id = '10000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'malformed country unexpectedly accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END;
$$;

\echo 'PASS: tenant currency snapshot PostgreSQL regression fixture'
