-- Disposable authenticated multi-branch CI fixture.
-- Apply ONLY to isolated staging project tycwwuzagdrfuidhbrqg.
-- PIN and activation code below are test-only credentials; never use them in production.
BEGIN;

INSERT INTO public.restaurants (id,restaurant_name)
VALUES ('get-order-mb-ci-20261228','Get Order Multi Branch CI Test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.restaurant_plans (
  restaurant_id,registered_via,restaurant_name,plan_status,trial_ends_at,
  activated_at,activation_required,initial_pin_hash,plan_tier,billing_cycle
)
VALUES (
  'get-order-mb-ci-20261228','admin','Get Order Multi Branch CI Test',
  'trial',now()+interval '30 days',now(),true,
  extensions.crypt('246810',extensions.gen_salt('bf')),
  'growth','month'
)
ON CONFLICT (restaurant_id) DO NOTHING;

INSERT INTO public.activation_codes (code,is_used,created_by,restaurant_id,initial_pin_hash,assigned_at,status,expires_at)
VALUES (
  'GO-MB-CI-20261228',false,'staging-ci',
  'get-order-mb-ci-20261228',
  extensions.crypt('246810',extensions.gen_salt('bf')),
  now(),'active',now()+interval '30 days'
)
ON CONFLICT DO NOTHING;

INSERT INTO public.restaurant_branches (id,restaurant_id,branch_name,address,area,phone,is_active,is_default)
VALUES
 ('a1a10000-0000-4000-8000-000000000001','get-order-mb-ci-20261228','CI Branch A','','','',true,true),
 ('b2b20000-0000-4000-8000-000000000002','get-order-mb-ci-20261228','CI Branch B','','','',true,false)
ON CONFLICT (id) DO NOTHING;

COMMIT;
