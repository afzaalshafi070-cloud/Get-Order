\set ON_ERROR_STOP on
BEGIN;

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

DO $roles$
BEGIN
  CREATE ROLE authenticated NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END
$roles$;
DO $roles$
BEGIN
  CREATE ROLE anon NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END
$roles$;

CREATE TABLE public.staging_admin_key (key_value text NOT NULL);
INSERT INTO public.staging_admin_key(key_value) VALUES ('ci-only-admin-key');

CREATE TABLE public.restaurant_plans (
  restaurant_id text PRIMARY KEY,
  registered_via text NOT NULL DEFAULT 'admin',
  recovery_hash text,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  action_type text NOT NULL,
  restaurant_id text NOT NULL,
  result text NOT NULL DEFAULT 'ok',
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION public._admin_assert(p_key text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $assert$
BEGIN
  IF p_key IS DISTINCT FROM (SELECT key_value FROM public.staging_admin_key LIMIT 1) THEN
    RAISE EXCEPTION 'ADMIN_UNAUTHORIZED';
  END IF;
END
$assert$;

\ir ../../supabase/ADMIN_RECOVERY_CODE_RESET.sql

DO $test$
DECLARE
  v_result jsonb;
  v_code text;
  v_second_code text;
  v_hash text;
  v_audit jsonb;
  v_unauthorized boolean := false;
  v_not_required boolean := false;
  v_not_found boolean := false;
BEGIN
  INSERT INTO public.restaurant_plans(restaurant_id,registered_via,recovery_hash)
  VALUES
    ('ci-self-registered','self',encode(extensions.digest('RC-OLD-CODE','sha256'),'hex')),
    ('ci-admin-registered','admin',NULL);

  BEGIN
    PERFORM public.admin_reset_recovery_code('wrong-admin-key','ci-self-registered');
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'ADMIN_UNAUTHORIZED' THEN
      v_unauthorized := true;
    ELSE
      RAISE;
    END IF;
  END;
  IF NOT v_unauthorized THEN RAISE EXCEPTION 'INVALID_ADMIN_KEY_NOT_REJECTED'; END IF;

  v_result := public.admin_reset_recovery_code('ci-only-admin-key','ci-self-registered');
  v_code := v_result->>'recovery_code';
  IF coalesce((v_result->>'ok')::boolean,false) IS NOT TRUE
     OR v_code !~ '^RC-[A-F0-9]{16}$' THEN
    RAISE EXCEPTION 'RECOVERY_CODE_FORMAT_OR_RESULT_INVALID';
  END IF;

  SELECT recovery_hash INTO v_hash
  FROM public.restaurant_plans WHERE restaurant_id='ci-self-registered';
  IF v_hash IS DISTINCT FROM encode(extensions.digest(upper(trim(v_code)),'sha256'),'hex') THEN
    RAISE EXCEPTION 'RECOVERY_HASH_MISMATCH';
  END IF;

  SELECT jsonb_build_object('details',details,'metadata',metadata)
    INTO v_audit
  FROM public.admin_audit_log
  WHERE action_type='reset_recovery_code'
    AND restaurant_id='ci-self-registered'
  ORDER BY created_at DESC LIMIT 1;

  IF v_audit->'details'->>'method' IS DISTINCT FROM 'admin_one_time_rotation'
     OR v_audit::text ILIKE '%' || v_code || '%' THEN
    RAISE EXCEPTION 'RECOVERY_AUDIT_LEAK_OR_METHOD_MISSING';
  END IF;

  v_result := public.admin_reset_recovery_code('ci-only-admin-key','ci-self-registered');
  v_second_code := v_result->>'recovery_code';
  IF v_second_code IS NULL OR v_second_code = v_code THEN
    RAISE EXCEPTION 'RECOVERY_CODE_ROTATION_DID_NOT_CHANGE_CODE';
  END IF;

  BEGIN
    PERFORM public.admin_reset_recovery_code('ci-only-admin-key','ci-admin-registered');
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'RECOVERY_NOT_REQUIRED' THEN
      v_not_required := true;
    ELSE
      RAISE;
    END IF;
  END;
  IF NOT v_not_required THEN RAISE EXCEPTION 'ADMIN_REGISTERED_RESTAURANT_SHOULD_NOT_ROTATE'; END IF;

  BEGIN
    PERFORM public.admin_reset_recovery_code('ci-only-admin-key','ci-no-such-restaurant');
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'RESTAURANT_NOT_FOUND' THEN
      v_not_found := true;
    ELSE
      RAISE;
    END IF;
  END;
  IF NOT v_not_found THEN RAISE EXCEPTION 'MISSING_RESTAURANT_NOT_REJECTED'; END IF;

  IF has_function_privilege('anon', to_regprocedure('public.admin_reset_recovery_code(text,text)'), 'EXECUTE') THEN
    RAISE EXCEPTION 'ANON_ROLE_CAN_EXECUTE_RECOVERY_RESET';
  END IF;
  IF NOT has_function_privilege('authenticated', to_regprocedure('public.admin_reset_recovery_code(text,text)'), 'EXECUTE') THEN
    RAISE EXCEPTION 'AUTHENTICATED_ROLE_CANNOT_EXECUTE_RECOVERY_RESET';
  END IF;

  RAISE NOTICE 'ADMIN_RECOVERY_CODE_RESET_TEST_PASS';
END
$test$;

ROLLBACK;
