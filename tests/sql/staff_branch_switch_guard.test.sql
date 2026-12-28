\set ON_ERROR_STOP on
BEGIN;

DO $roles$
BEGIN
  CREATE ROLE anon NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END
$roles$;
DO $roles$
BEGIN
  CREATE ROLE authenticated NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END
$roles$;
DO $roles$
BEGIN
  CREATE ROLE service_role NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END
$roles$;

CREATE TABLE public.restaurant_branches (
  id uuid PRIMARY KEY,
  restaurant_id text NOT NULL,
  branch_name text NOT NULL,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE public.sessions (
  id uuid PRIMARY KEY,
  restaurant_id text NOT NULL,
  branch_id uuid,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE public.staff_access (
  session_id uuid PRIMARY KEY REFERENCES public.sessions(id),
  tab_secret text NOT NULL
);

CREATE OR REPLACE FUNCTION public.assert_staff_for_session(
  p_session_id uuid,
  p_tab_secret text
)
RETURNS public.sessions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $assert$
DECLARE
  v_session public.sessions%rowtype;
BEGIN
  SELECT s.* INTO v_session
  FROM public.sessions s
  JOIN public.staff_access a ON a.session_id=s.id
  WHERE s.id=p_session_id
    AND s.is_active=true
    AND a.tab_secret=p_tab_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STAFF_SESSION_NOT_AUTHORIZED';
  END IF;
  RETURN v_session;
END
$assert$;

\ir ../../supabase/migrations/20261228130000_prevent_live_branch_reassignment.sql

INSERT INTO public.restaurant_branches(id,restaurant_id,branch_name,is_active)
VALUES
 ('a1a10000-0000-4000-8000-000000000001','ci-restaurant','Branch A',true),
 ('b2b20000-0000-4000-8000-000000000002','ci-restaurant','Branch B',true);

INSERT INTO public.sessions(id,restaurant_id,branch_id,is_active)
VALUES
 ('e3e30000-0000-4000-8000-000000000001','ci-restaurant','a1a10000-0000-4000-8000-000000000001',true);

INSERT INTO public.staff_access(session_id,tab_secret)
VALUES ('e3e30000-0000-4000-8000-000000000001','ci-tab-secret');

DO $test$
DECLARE
  v_result jsonb;
  v_branch_id uuid;
  v_rejected boolean := false;
  v_missing boolean := false;
BEGIN
  v_result := public.staff_set_current_branch(
    'e3e30000-0000-4000-8000-000000000001',
    'ci-tab-secret',
    'a1a10000-0000-4000-8000-000000000001'
  );
  IF coalesce((v_result->>'already_current')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SAME_BRANCH_SHOULD_RETURN_ALREADY_CURRENT';
  END IF;

  BEGIN
    PERFORM public.staff_set_current_branch(
      'e3e30000-0000-4000-8000-000000000001',
      'ci-tab-secret',
      'b2b20000-0000-4000-8000-000000000002'
    );
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='BRANCH_SWITCH_REQUIRES_LOGIN' THEN
      v_rejected := true;
    ELSE
      RAISE;
    END IF;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'LIVE_BRANCH_REASSIGNMENT_WAS_NOT_REJECTED';
  END IF;

  SELECT branch_id INTO v_branch_id
  FROM public.sessions
  WHERE id='e3e30000-0000-4000-8000-000000000001';
  IF v_branch_id IS DISTINCT FROM 'a1a10000-0000-4000-8000-000000000001'::uuid THEN
    RAISE EXCEPTION 'SESSION_BRANCH_ID_CHANGED_AFTER_REJECTED_SWITCH';
  END IF;

  BEGIN
    PERFORM public.staff_set_current_branch(
      'e3e30000-0000-4000-8000-000000000001',
      'ci-tab-secret',
      'c5c50000-0000-4000-8000-000000000005'
    );
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM='BRANCH_NOT_FOUND' THEN
      v_missing := true;
    ELSE
      RAISE;
    END IF;
  END;
  IF NOT v_missing THEN
    RAISE EXCEPTION 'UNKNOWN_BRANCH_NOT_REJECTED';
  END IF;

  IF has_function_privilege('anon',to_regprocedure('public.staff_set_current_branch(uuid,text,uuid)'),'EXECUTE') THEN
    RAISE EXCEPTION 'ANON_CAN_EXECUTE_BRANCH_SWITCH';
  END IF;
  IF NOT has_function_privilege('authenticated',to_regprocedure('public.staff_set_current_branch(uuid,text,uuid)'),'EXECUTE') THEN
    RAISE EXCEPTION 'AUTHENTICATED_CANNOT_EXECUTE_BRANCH_SWITCH';
  END IF;

  RAISE NOTICE 'STAFF_BRANCH_SWITCH_GUARD_TEST_PASS';
END
$test$;

ROLLBACK;
