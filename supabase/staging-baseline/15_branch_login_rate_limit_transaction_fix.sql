-- Staging-only: make branch-login PIN failures durable so throttling works.
-- Return a structured error for INVALID_PIN instead of rethrowing it. A rethrow
-- aborts the RPC transaction and rolls the counter write back.

CREATE OR REPLACE FUNCTION public.staff_login_branch(
  p_restaurant_name text,
  p_pin text,
  p_activation_code text,
  p_tab_secret text,
  p_silent boolean,
  p_device_token text,
  p_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_slug text := btrim(lower(regexp_replace(coalesce(p_restaurant_name, ''), '[^a-zA-Z0-9]+', '-', 'g')), '-');
  v_ip text := public.rate_limit_client_ip();
  v_uid_bucket text;
  v_ip_bucket text;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF length(v_slug) < 2 OR length(v_slug) > 80 THEN
    RAISE EXCEPTION 'INVALID_RESTAURANT';
  END IF;

  v_uid_bucket := 'staff-pin:uid:' || encode(digest(v_slug || ':' || v_uid::text, 'sha256'), 'hex');
  v_ip_bucket := CASE
    WHEN v_ip IS NULL OR v_ip = 'unknown' THEN NULL
    ELSE 'staff-pin:ip:' || encode(digest(v_slug || ':' || v_ip, 'sha256'), 'hex')
  END;

  IF public.rate_limit_blocked(v_uid_bucket)
     OR (v_ip_bucket IS NOT NULL AND public.rate_limit_blocked(v_ip_bucket)) THEN
    RAISE EXCEPTION 'STAFF_LOGIN_TEMPORARILY_BLOCKED';
  END IF;

  BEGIN
    v_result := public._staff_login_branch_unratelimited(
      p_restaurant_name, p_pin, p_activation_code, p_tab_secret, p_silent, p_device_token, p_branch_id
    );
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'INVALID_PIN' THEN
      -- A rethrown exception aborts this RPC and rolls the counter write back.
      PERFORM public.rate_limit_record_failure(v_uid_bucket, 5, 900, 900);
      IF v_ip_bucket IS NOT NULL THEN
        PERFORM public.rate_limit_record_failure(v_ip_bucket, 30, 900, 900);
      END IF;
      RETURN jsonb_build_object('ok', false, 'code', 'INVALID_PIN');
    END IF;
    RAISE;
  END;

  DELETE FROM public.rate_limit_counters WHERE bucket_key = v_uid_bucket;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_login_branch(text,text,text,text,boolean,text,uuid) TO authenticated, service_role;
