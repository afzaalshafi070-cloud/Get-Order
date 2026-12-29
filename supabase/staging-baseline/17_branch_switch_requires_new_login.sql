-- Do not mutate a live session's branch_id after its QR code and branch data
-- have been issued. Branch changes must use logout + branch-aware login so the
-- new branch receives its own session/QR and branch-scoped data snapshot.

CREATE OR REPLACE FUNCTION public.staff_set_current_branch(
  p_session_id uuid,
  p_tab_secret text,
  p_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_session sessions%rowtype;
  v_branch restaurant_branches%rowtype;
BEGIN
  v_session := public.assert_staff_for_session(p_session_id, p_tab_secret);

  SELECT *
    INTO v_branch
    FROM public.restaurant_branches
   WHERE id = p_branch_id
     AND restaurant_id = v_session.restaurant_id
     AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'BRANCH_NOT_FOUND';
  END IF;

  IF v_session.branch_id = v_branch.id THEN
    RETURN jsonb_build_object(
      'ok', true,
      'branch_id', v_branch.id,
      'branch_name', v_branch.branch_name,
      'already_current', true
    );
  END IF;

  -- Never update sessions.branch_id here. That would reassign a live session's
  -- QR secret and existing menu/orders to a different branch.
  RAISE EXCEPTION 'BRANCH_SWITCH_REQUIRES_LOGIN';
END;
$function$;

REVOKE ALL ON FUNCTION public.staff_set_current_branch(uuid,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_set_current_branch(uuid,text,uuid) TO authenticated, service_role;
