-- Real staging integration test for branch-scoped rider RPCs and dispatch helpers.
-- All records are synthetic and removed by ROLLBACK. Run only on Get Order Staging.
\set ON_ERROR_STOP 1
BEGIN;

INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
VALUES
 ('10000000-0000-4000-8000-000000000001','authenticated','authenticated','branch-staff-a@example.test','',now(),now(),now()),
 ('10000000-0000-4000-8000-000000000002','authenticated','authenticated','branch-staff-b@example.test','',now(),now(),now()),
 ('10000000-0000-4000-8000-000000000003','authenticated','authenticated','branch-rider-a@example.test','',now(),now(),now());

INSERT INTO public.restaurants (id,restaurant_name)
VALUES ('__go_rider_rpc_fixture__','Get Order Rider RPC Fixture');

INSERT INTO public.restaurant_branches (id,restaurant_id,branch_name,is_default,is_active)
VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','__go_rider_rpc_fixture__','Branch A',true,true),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','__go_rider_rpc_fixture__','Branch B',false,true);

INSERT INTO public.sessions (id,user_id,restaurant_id,restaurant_name,is_active,branch_id,shift_started_at)
VALUES
 ('11111111-1111-4111-8111-111111111111','10000000-0000-4000-8000-000000000001','__go_rider_rpc_fixture__','Get Order Rider RPC Fixture',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',now()),
 ('22222222-2222-4222-8222-222222222222','10000000-0000-4000-8000-000000000002','__go_rider_rpc_fixture__','Get Order Rider RPC Fixture',true,'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',now());

INSERT INTO public.staff_access (session_id,user_id,tab_secret)
VALUES
 ('11111111-1111-4111-8111-111111111111','10000000-0000-4000-8000-000000000001','test-tab-secret-a'),
 ('22222222-2222-4222-8222-222222222222','10000000-0000-4000-8000-000000000002','test-tab-secret-b');

INSERT INTO public.delivery_areas (session_id,name,delivery_charge,charge)
VALUES
 ('11111111-1111-4111-8111-111111111111','Central',100,100),
 ('11111111-1111-4111-8111-111111111111','North',150,150),
 ('22222222-2222-4222-8222-222222222222','Central',100,100),
 ('22222222-2222-4222-8222-222222222222','South',175,175);

DO $test$
DECLARE
  v_areas jsonb;
  v_created jsonb;
  v_rider_a uuid;
  v_rider_no_area uuid;
  v_legacy uuid := '50000000-0000-4000-8000-000000000001';
  v_result jsonb;
  v_rejected boolean;
  v_assignment_count int;
  v_primary_area text;
  v_picked uuid;
  v_rows jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  PERFORM set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);

  v_areas := public.staff_list_branch_rider_areas(
    '11111111-1111-4111-8111-111111111111','test-tab-secret-a'
  );
  IF v_areas IS DISTINCT FROM '["Central","North"]'::jsonb THEN
    RAISE EXCEPTION 'FAIL: Branch A configured areas wrong: %',v_areas;
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.staff_create_rider(
      '11111111-1111-4111-8111-111111111111','test-tab-secret-a',
      'Invalid Area Rider','03000000001','1234',NULL,NULL,NULL,'South'
    );
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='AREA_NOT_CONFIGURED_FOR_BRANCH' THEN v_rejected:=true; ELSE RAISE; END IF;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'FAIL: staff_create_rider accepted another branch area'; END IF;

  v_created := public.staff_create_rider(
    '11111111-1111-4111-8111-111111111111','test-tab-secret-a',
    'Rider Branch A','03000000002','1234',NULL,NULL,NULL,'North'
  );
  v_rider_a := (v_created->>'rider_id')::uuid;
  IF v_rider_a IS NULL OR (v_created->>'branch_id')::uuid <> 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' THEN
    RAISE EXCEPTION 'FAIL: rider was not created against Branch A';
  END IF;

  v_created := public.staff_create_rider(
    '11111111-1111-4111-8111-111111111111','test-tab-secret-a',
    'Rider No Area','03000000003','1234',NULL,NULL,NULL,NULL
  );
  v_rider_no_area := (v_created->>'rider_id')::uuid;

  INSERT INTO public.riders(id,restaurant_id,full_name,phone,pin_hash,duty_status,primary_area)
  VALUES(v_legacy,'__go_rider_rpc_fixture__','Legacy Unassigned Rider','03000000004','test-only-hash','OFF_DUTY',NULL);

  v_rows := public.staff_list_riders(
    '11111111-1111-4111-8111-111111111111','test-tab-secret-a'
  );
  IF jsonb_array_length(v_rows)<>3 THEN
    RAISE EXCEPTION 'FAIL: Branch A list should include 2 branch riders and 1 unassigned legacy rider: %',v_rows;
  END IF;

  -- Branch A staff assigns an unassigned legacy rider to its own branch/area.
  PERFORM public.staff_assign_existing_rider(
    '11111111-1111-4111-8111-111111111111','test-tab-secret-a',v_legacy,'Central'
  );

  -- Branch B staff cannot reassign a rider already owned by Branch A.
  PERFORM set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
  PERFORM set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000002","role":"authenticated"}',true);
  v_rejected := false;
  BEGIN
    PERFORM public.staff_assign_existing_rider(
      '22222222-2222-4222-8222-222222222222','test-tab-secret-b',v_rider_a,'Central'
    );
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM='RIDER_ALREADY_ASSIGNED_TO_BRANCH' THEN v_rejected:=true; ELSE RAISE; END IF;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'FAIL: Branch B reassigned Branch A rider'; END IF;

  v_areas := public.staff_list_branch_rider_areas(
    '22222222-2222-4222-8222-222222222222','test-tab-secret-b'
  );
  IF v_areas IS DISTINCT FROM '["Central","South"]'::jsonb THEN
    RAISE EXCEPTION 'FAIL: Branch B area list crossed branches: %',v_areas;
  END IF;

  v_rows := public.staff_list_riders(
    '22222222-2222-4222-8222-222222222222','test-tab-secret-b'
  );
  IF jsonb_array_length(v_rows)<>1 OR (v_rows->0->>'id')::uuid<>v_legacy THEN
    RAISE EXCEPTION 'FAIL: Branch B rider list exposed Branch A rider: %',v_rows;
  END IF;

  -- Profile RPC must ignore rider-supplied area, including an unconfigured name.
  INSERT INTO public.rider_portal_sessions(rider_id,restaurant_id,auth_user_id,token_hash)
  VALUES(
    v_rider_a,'__go_rider_rpc_fixture__','10000000-0000-4000-8000-000000000003',
    encode(extensions.digest('test-only-portal-token','sha256'),'hex')
  );

  PERFORM set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
  PERFORM set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated"}',true);

  v_result := public.rider_portal_update_profile(
    'test-only-portal-token','Rider Branch A Updated','03000000002',NULL,NULL,NULL,
    'Unconfigured Area',NULL
  );
  IF v_result->>'primary_area' IS DISTINCT FROM 'North' THEN
    RAISE EXCEPTION 'FAIL: rider profile update changed staff-approved primary area: %',v_result;
  END IF;

  SELECT count(*) INTO v_assignment_count
  FROM public.rider_area_assignments
  WHERE rider_id=v_rider_a AND branch_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND lower(btrim(area_name))='north';
  IF v_assignment_count<>1 THEN
    RAISE EXCEPTION 'FAIL: rider profile edit altered approved area assignment';
  END IF;

  -- Rider identity is valid only for its own branch.
  IF NOT public.is_actor_for_session('11111111-1111-4111-8111-111111111111') THEN
    RAISE EXCEPTION 'FAIL: rider not recognized in assigned branch';
  END IF;
  IF public.is_actor_for_session('22222222-2222-4222-8222-222222222222') THEN
    RAISE EXCEPTION 'FAIL: rider identity authorized for a different branch';
  END IF;

  -- Branch-scoped dispatch: identical area names never cross branch boundaries.
  UPDATE public.riders SET duty_status='AVAILABLE' WHERE id IN (v_rider_a,v_rider_no_area,v_legacy);
  v_picked := public.pick_fair_rider_for_branch(
    '__go_rider_rpc_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','North'
  );
  IF v_picked IS DISTINCT FROM v_rider_a THEN
    RAISE EXCEPTION 'FAIL: Branch A North dispatch chose wrong rider: %',v_picked;
  END IF;

  v_picked := public.pick_fair_rider_for_branch(
    '__go_rider_rpc_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Central'
  );
  IF v_picked IS DISTINCT FROM v_legacy THEN
    RAISE EXCEPTION 'FAIL: Branch A Central dispatch did not choose its own approved rider: %',v_picked;
  END IF;

  -- Branch B cannot select any Branch A rider, even when area names overlap.
  v_picked := public.pick_fair_rider_for_branch(
    '__go_rider_rpc_fixture__','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Central'
  );
  IF v_picked IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: Branch B selected a rider assigned only to Branch A: %',v_picked;
  END IF;

  -- An order without an area may select only a rider assigned to that same branch.
  v_picked := public.pick_fair_rider_for_branch(
    '__go_rider_rpc_fixture__','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',NULL
  );
  IF v_picked IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.riders r
    WHERE r.id=v_picked AND r.branch_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  ) THEN
    RAISE EXCEPTION 'FAIL: no-area dispatch did not stay inside Branch A';
  END IF;

  RAISE NOTICE 'PASS: real staging rider RPCs validate configured areas, protect approved profiles, isolate staff lists, bind legacy riders to one branch, and dispatch by exact branch + area';
END;
$test$;

ROLLBACK;
