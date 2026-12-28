-- Real staging-table test of branch-scoped rider selection.
-- Uses synthetic rows only and always rolls the transaction back.
\set ON_ERROR_STOP 1
BEGIN;

INSERT INTO public.restaurants (id,restaurant_name)
VALUES ('__go_branch_picker_fixture__','Get Order Branch Picker Fixture');

INSERT INTO public.restaurant_branches (id,restaurant_id,branch_name,is_default,is_active)
VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','__go_branch_picker_fixture__','Picker Branch A',true,true),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','__go_branch_picker_fixture__','Picker Branch B',false,true);

INSERT INTO public.riders (id,restaurant_id,branch_id,full_name,phone,pin_hash,duty_status,primary_area)
VALUES
 ('30000000-0000-4000-8000-000000000001','__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Rider A North','03000000001','fixture-hash','AVAILABLE','North'),
 ('30000000-0000-4000-8000-000000000002','__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Rider A No Area','03000000002','fixture-hash','AVAILABLE',NULL),
 ('30000000-0000-4000-8000-000000000003','__go_branch_picker_fixture__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Rider B Central','03000000003','fixture-hash','AVAILABLE','Central'),
 ('30000000-0000-4000-8000-000000000004','__go_branch_picker_fixture__',NULL,'Legacy Unassigned','03000000004','fixture-hash','AVAILABLE',NULL);

INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
VALUES
 ('30000000-0000-4000-8000-000000000001','__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','North'),
 ('30000000-0000-4000-8000-000000000003','__go_branch_picker_fixture__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Central');

DO $test$
DECLARE picked uuid; rejected boolean:=false;
BEGIN
  picked:=public.pick_fair_rider_for_branch(
    '__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','North'
  );
  IF picked IS DISTINCT FROM '30000000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'FAIL: Branch A North did not select its assigned rider: %',picked;
  END IF;

  picked:=public.pick_fair_rider_for_branch(
    '__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Central'
  );
  IF picked IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: Branch A used cross-branch or unassigned fallback: %',picked;
  END IF;

  picked:=public.pick_fair_rider_for_branch(
    '__go_branch_picker_fixture__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Central'
  );
  IF picked IS DISTINCT FROM '30000000-0000-4000-8000-000000000003' THEN
    RAISE EXCEPTION 'FAIL: Branch B Central did not select its own rider: %',picked;
  END IF;

  picked:=public.pick_fair_rider_for_branch(
    '__go_branch_picker_fixture__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','North'
  );
  IF picked IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: Branch B selected a rider assigned only to Branch A: %',picked;
  END IF;

  picked:=public.pick_fair_rider_for_branch(
    '__go_branch_picker_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',NULL
  );
  IF picked IS NULL OR NOT EXISTS(
    SELECT 1 FROM public.riders r
    WHERE r.id=picked AND r.branch_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  ) THEN
    RAISE EXCEPTION 'FAIL: no-area order was not restricted to the chosen branch: %',picked;
  END IF;

  BEGIN
    INSERT INTO public.rider_area_assignments(rider_id,restaurant_id,branch_id,area_name)
    VALUES ('30000000-0000-4000-8000-000000000001','__go_branch_picker_fixture__',
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','An unrelated area');
    RAISE EXCEPTION 'FAIL: cross-branch rider assignment unexpectedly succeeded';
  EXCEPTION WHEN foreign_key_violation THEN
    NULL;
  END;

  RAISE NOTICE 'PASS: actual staging dispatch picker enforces branch + area, no fallback, and branch-only no-area routing';
END;
$test$;

ROLLBACK;
