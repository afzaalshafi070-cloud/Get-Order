-- Restore the production private rate-limit helper into isolated staging.
-- Keep the schema and function inaccessible to browser roles; SECURITY DEFINER
-- public RPCs and existing table triggers call it as their postgres owner.

CREATE SCHEMA IF NOT EXISTS private AUTHORIZATION postgres;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.enforce_table_rate_limit(
  p_session_id uuid,
  p_table_id text,
  p_action text,
  p_limit integer,
  p_window_seconds integer DEFAULT 60
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_count integer;
  v_lock bigint;
BEGIN
  IF p_session_id IS NULL OR nullif(trim(p_table_id), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid session or table.' USING errcode = '22023';
  END IF;

  IF p_limit < 1 OR p_window_seconds < 1 THEN
    RAISE EXCEPTION 'Invalid rate-limit configuration.' USING errcode = '22023';
  END IF;

  v_lock := hashtextextended(
    p_session_id::text || ':' || lower(trim(p_table_id)) || ':' || lower(trim(p_action)),
    0
  );
  PERFORM pg_advisory_xact_lock(v_lock);

  IF lower(trim(p_action)) = 'order' THEN
    SELECT count(*)
      INTO v_count
      FROM public.orders o
     WHERE o.session_id = p_session_id
       AND o.table_id = p_table_id
       AND o.created_at >= now() - make_interval(secs => p_window_seconds);
  ELSIF lower(trim(p_action)) = 'alert' THEN
    SELECT count(*)
      INTO v_count
      FROM public.alerts a
     WHERE a.session_id = p_session_id
       AND a.table_id = p_table_id
       AND a.created_at >= now() - make_interval(secs => p_window_seconds);
  ELSE
    RAISE EXCEPTION 'Unsupported rate-limit action.' USING errcode = '22023';
  END IF;

  IF v_count >= p_limit THEN
    RAISE EXCEPTION 'Too many requests. Please wait a minute and try again.'
      USING errcode = 'P0001';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION private.enforce_table_rate_limit(uuid,text,text,integer,integer)
  FROM PUBLIC, anon, authenticated;
