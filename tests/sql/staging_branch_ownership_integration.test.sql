-- Exercise the real staging tables and foreign keys, not stand-in tables.
-- All synthetic data is enclosed in a transaction and rolled back.
BEGIN;

INSERT INTO public.restaurants (id, restaurant_name)
VALUES
 ('__go_branch_fixture_r1_20261228__','Get Order Branch Fixture One'),
 ('__go_branch_fixture_r2_20261228__','Get Order Branch Fixture Two');

INSERT INTO public.restaurant_branches
 (id, restaurant_id, branch_name, is_active, is_default)
VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','__go_branch_fixture_r1_20261228__','Fixture Branch A',true,true),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','__go_branch_fixture_r1_20261228__','Fixture Branch B',true,false),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccccc','__go_branch_fixture_r2_20261228__','Other Restaurant Branch',true,true);

INSERT INTO public.sessions
 (id, restaurant_id, restaurant_name, branch_id, is_active)
VALUES
 ('11111111-1111-4111-8111-111111111111','__go_branch_fixture_r1_20261228__','Get Order Branch Fixture One','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true),
 ('22222222-2222-4222-8222-222222222222','__go_branch_fixture_r1_20261228__','Get Order Branch Fixture One','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);

INSERT INTO public.branch_delivery_areas
 (id, branch_id, restaurant_id, area_name, charge)
VALUES
 ('dddddddd-dddd-4ddd-8ddd-dddddddddddd','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','__go_branch_fixture_r1_20261228__','Central',100),
 ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','__go_branch_fixture_r1_20261228__','Central',150);

INSERT INTO public.riders
 (id, restaurant_id, branch_id, full_name, phone, pin_hash)
VALUES
 ('33333333-3333-4333-8333-333333333333','__go_branch_fixture_r1_20261228__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Fixture Rider A','0000000001','test-only-not-a-real-pin-hash'),
 ('44444444-4444-4444-8444-444444444444','__go_branch_fixture_r1_20261228__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Fixture Rider B','0000000002','test-only-not-a-real-pin-hash');

INSERT INTO public.rider_area_assignments
 (rider_id, restaurant_id, branch_id, area_name)
VALUES
 ('33333333-3333-4333-8333-333333333333','__go_branch_fixture_r1_20261228__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Central'),
 ('44444444-4444-4444-8444-444444444444','__go_branch_fixture_r1_20261228__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Central');

DO $verify$
DECLARE
  rejected boolean;
  picked integer;
BEGIN
  -- Two active shifts for different branches of one restaurant are allowed.
  IF (SELECT count(*) FROM public.sessions
      WHERE restaurant_id='__go_branch_fixture_r1_20261228__' AND is_active) <> 2 THEN
    RAISE EXCEPTION 'FAIL: independent active sessions for two branches were not retained';
  END IF;

  -- Same-branch active-session uniqueness remains enforced.
  rejected := false;
  BEGIN
    INSERT INTO public.sessions
      (id,restaurant_id,restaurant_name,branch_id,is_active)
    VALUES
      ('55555555-5555-4555-8555-555555555555','__go_branch_fixture_r1_20261228__',
       'Get Order Branch Fixture One','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
  EXCEPTION WHEN unique_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'FAIL: a second active session for the same branch was accepted';
  END IF;

  -- Rider cannot be assigned to the other branch even within the same restaurant.
  rejected := false;
  BEGIN
    INSERT INTO public.rider_area_assignments
      (rider_id,restaurant_id,branch_id,area_name)
    VALUES
      ('33333333-3333-4333-8333-333333333333','__go_branch_fixture_r1_20261228__',
       'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','A different test area');
  EXCEPTION WHEN foreign_key_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'FAIL: rider branch-A assignment accepted branch-B ownership';
  END IF;

  -- A rider cannot reference a branch belonging to another restaurant.
  rejected := false;
  BEGIN
    INSERT INTO public.riders
      (id,restaurant_id,branch_id,full_name,phone,pin_hash)
    VALUES
      ('77777777-7777-4777-8777-777777777777','__go_branch_fixture_r1_20261228__',
       'cccccccc-cccc-4ccc-8ccc-cccccccccccc','Invalid Fixture Rider','0000000003',
       'test-only-not-a-real-pin-hash');
  EXCEPTION WHEN foreign_key_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'FAIL: rider accepted branch owned by another restaurant';
  END IF;

  -- Session and branch-delivery-area ownership must be restaurant-consistent.
  rejected := false;
  BEGIN
    INSERT INTO public.sessions
      (id,restaurant_id,restaurant_name,branch_id,is_active)
    VALUES
      ('88888888-8888-4888-8888-888888888888','__go_branch_fixture_r2_20261228__',
       'Get Order Branch Fixture Two','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
  EXCEPTION WHEN foreign_key_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'FAIL: session accepted a branch belonging to another restaurant';
  END IF;

  rejected := false;
  BEGIN
    INSERT INTO public.branch_delivery_areas
      (branch_id,restaurant_id,area_name,charge)
    VALUES
      ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','__go_branch_fixture_r2_20261228__','Invalid Area',0);
  EXCEPTION WHEN foreign_key_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'FAIL: delivery area accepted a branch belonging to another restaurant';
  END IF;

  RAISE NOTICE 'PASS: real staging schema allows concurrent branch sessions and rejects same-branch duplicate sessions, cross-branch rider assignment, and cross-restaurant ownership mismatches';
END
$verify$;

ROLLBACK;
