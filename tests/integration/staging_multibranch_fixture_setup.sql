-- Disposable authenticated multi-branch CI fixture.
-- Apply ONLY to isolated staging project tycwwuzagdrfuidhbrqg.
-- First run tests/integration/staging_multibranch_fixture_cleanup.sql.
-- Only Branch A has a session. The smoke test must create Branch B's first
-- shift from Branch A, including an independent menu/size snapshot.

BEGIN;

INSERT INTO public.restaurants(id,restaurant_name)
VALUES ('get-order-mb-ci-20261229c','Get Order Multi Branch CI Test 29 Dec C');

INSERT INTO public.restaurant_plans(
  restaurant_id,registered_via,restaurant_name,plan_status,trial_ends_at,
  activated_at,activation_required,initial_pin_hash,plan_tier,billing_cycle
)
VALUES (
  'get-order-mb-ci-20261229c','admin','Get Order Multi Branch CI Test 29 Dec C',
  'trial',now()+interval '30 days',now(),false,
  null,'growth','month'
);

INSERT INTO public.restaurant_branches(id,restaurant_id,branch_name,address,area,phone,is_active,is_default)
VALUES
 ('a1a10000-0000-4000-8000-000000000301','get-order-mb-ci-20261229c','CI Branch A','','','',true,true),
 ('b2b20000-0000-4000-8000-000000000302','get-order-mb-ci-20261229c','CI Branch B','','','',true,false);

INSERT INTO public.sessions(
  id,restaurant_id,restaurant_name,pin_hash,qr_secret,rider_secret,is_active,
  shift_started_at,last_seen_at,tax_percent,tax_label,branch_id
)
VALUES (
  'c3c30000-0000-4000-8000-000000000303',
  'get-order-mb-ci-20261229c','Get Order Multi Branch CI Test 29 Dec C',
  extensions.crypt('246810',extensions.gen_salt('bf')),
  encode(gen_random_bytes(16),'hex'),encode(gen_random_bytes(24),'hex'),
  true,now(),now(),0,'Tax','a1a10000-0000-4000-8000-000000000301'
);

INSERT INTO public.delivery_areas(session_id,name,charge,delivery_charge)
VALUES ('c3c30000-0000-4000-8000-000000000303','Central',0,0);

COMMIT;
