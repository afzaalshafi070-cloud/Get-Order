-- Read-only consolidated verification for Get Order multi-branch staging.
-- Run only on isolated staging project tycwwuzagdrfuidhbrqg.
DO $verify$
DECLARE
  v int;
  d text;
BEGIN
  SELECT count(*) INTO v FROM information_schema.tables
  WHERE table_schema='public' AND table_type='BASE TABLE';
  IF v<>50 THEN RAISE EXCEPTION 'Expected 50 public tables, got %',v; END IF;

  SELECT count(*) INTO v FROM information_schema.columns
  WHERE table_schema='public' AND table_name<>'staging_admin_key';
  IF v<>541 THEN RAISE EXCEPTION 'Expected 541 application columns including branch_id fields, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_constraint c
  JOIN pg_class r ON r.oid=c.conrelid JOIN pg_namespace n ON n.oid=r.relnamespace
  WHERE n.nspname='public';
  IF v<>140 THEN RAISE EXCEPTION 'Expected 140 public constraints after rider-area uniqueness migration, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_indexes WHERE schemaname='public';
  IF v<>138 THEN RAISE EXCEPTION 'Expected 138 public indexes, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_policies WHERE schemaname='public';
  IF v<>50 THEN RAISE EXCEPTION 'Expected 50 public RLS policies, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND NOT t.tgisinternal;
  IF v<>15 THEN RAISE EXCEPTION 'Expected 15 public triggers, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prokind IN ('f','p');
  IF v<>214 THEN RAISE EXCEPTION 'Expected 214 public functions including staging helpers and branch RPCs, got %',v; END IF;

  SELECT count(*) INTO v FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relrowsecurity;
  IF v<>50 THEN RAISE EXCEPTION 'Expected RLS enabled on all 50 public tables, got %',v; END IF;

  SELECT count(*) INTO v FROM storage.buckets;
  IF v<>4 THEN RAISE EXCEPTION 'Expected 4 Storage buckets, got %',v; END IF;
  SELECT count(*) INTO v FROM pg_policies WHERE schemaname='storage';
  IF v<>16 THEN RAISE EXCEPTION 'Expected 16 Storage policies, got %',v; END IF;
  SELECT count(*) INTO v FROM pg_publication_tables
  WHERE pubname='supabase_realtime' AND schemaname='public';
  IF v<>8 THEN RAISE EXCEPTION 'Expected 8 app tables in supabase_realtime, got %',v; END IF;

  -- Every branch ownership FK must be validated before integration tests.
  SELECT count(*) INTO v FROM pg_constraint
  WHERE conname IN (
    'sessions_branch_restaurant_fkey',
    'branch_delivery_areas_branch_restaurant_fkey',
    'riders_branch_restaurant_fkey',
    'rider_area_assignments_branch_restaurant_fkey',
    'rider_area_assignments_rider_branch_fkey'
  ) AND convalidated;
  IF v<>5 THEN RAISE EXCEPTION 'Expected all 5 branch ownership FKs validated, got %',v; END IF;

  -- Branch login RPC uses the shared rate-limited path, scopes active/prior sessions,
  -- writes branch_id to new sessions, and returns branch names only after PIN check.
  SELECT pg_get_functiondef('public.staff_login_branch(text,text,text,text,boolean,text,uuid)'::regprocedure)
  INTO d;
  IF d IS NULL OR position('rate_limit_counters' in d)=0
     OR position('branch_id' in d)=0
     OR position('p_branch_id' in d)=0 THEN
    RAISE EXCEPTION 'Branch login RPC missing rate-limit or branch selection contract';
  END IF;

  SELECT pg_get_functiondef('public._staff_login_branch_unratelimited(text,text,text,text,boolean,text,uuid)'::regprocedure)
  INTO d;
  IF position('branch_selection_required' in d)=0
     OR position('branch_id = v_branch_id and is_active = true' in d)=0
     OR position('v_has_old' in d)=0
     OR position('tax_label, branch_id' in d)=0
     OR position('exception when others then null' in lower(d))>0 THEN
    RAISE EXCEPTION 'Internal branch login implementation is missing a required safeguard';
  END IF;

  -- Rider profile updates cannot rewrite approved routing; dispatch is explicit-branch only.
  SELECT pg_get_functiondef('public.rider_portal_update_profile(text,text,text,text,text,text,text,text)'::regprocedure)
  INTO d;
  IF position('p_primary_area is deliberately ignored' in lower(d))=0
     OR position('delete from public.rider_area_assignments' in lower(d))>0 THEN
    RAISE EXCEPTION 'Rider profile RPC may alter staff-approved routing';
  END IF;

  SELECT pg_get_functiondef('public.dispatch_waiting_deliveries_impl(text,integer)'::regprocedure)
  INTO d;
  IF position('branch_selection_required' in d)=0
     OR position('cardinality(v_branches)' in d)=0 THEN
    RAISE EXCEPTION 'Ambiguous multi-branch dispatch does not fail closed';
  END IF;

  SELECT pg_get_functiondef('public.dispatch_waiting_deliveries_for_branch(text,uuid,integer)'::regprocedure)
  INTO d;
  IF position('s.branch_id=p_branch_id' in d)=0
     OR position('branch_not_active' in d)=0 THEN
    RAISE EXCEPTION 'Explicit branch dispatch helper is not branch-bound';
  END IF;

  -- New internal branch dispatch helper must not be callable by API users.
  SELECT count(*) INTO v
  FROM aclexplode(coalesce(
    (SELECT proacl FROM pg_proc WHERE oid='public.dispatch_waiting_deliveries_for_branch(text,uuid,integer)'::regprocedure),
    acldefault('f',(SELECT proowner FROM pg_proc WHERE oid='public.dispatch_waiting_deliveries_for_branch(text,uuid,integer)'::regprocedure))
  )) x
  LEFT JOIN pg_roles r ON r.oid=x.grantee
  WHERE r.rolname IN ('anon','authenticated') OR x.grantee=0;
  IF v<>0 THEN RAISE EXCEPTION 'Internal branch dispatch helper is exposed to public/anon/authenticated'; END IF;

  -- No synthetic fixtures or production data should be present.
  SELECT count(*) INTO v FROM auth.users;
  IF v<>0 THEN RAISE EXCEPTION 'Staging Auth users found; expected zero before real-auth tests'; END IF;
  SELECT count(*) INTO v FROM public.restaurants WHERE id LIKE '__go_%fixture%';
  IF v<>0 THEN RAISE EXCEPTION 'Synthetic fixture restaurants remain after rollback'; END IF;
  SELECT count(*) INTO v FROM storage.objects;
  IF v<>0 THEN RAISE EXCEPTION 'Staging Storage objects found; expected no production objects'; END IF;

  RAISE NOTICE 'PASS: multi-branch staging schema counts, ownership FKs, rate-limited branch login contract, rider profile/dispatch isolation, ACLs and fixture cleanup';
END
$verify$;
