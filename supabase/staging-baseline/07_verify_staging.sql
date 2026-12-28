-- Read-only structural parity assertions for the isolated Get Order staging project.
-- Run only against staging project tycwwuzagdrfuidhbrqg. No rows or objects are modified.
DO $verify$
DECLARE
  v int;
  v_hash text;
BEGIN
  SELECT count(*) INTO v FROM information_schema.tables
   WHERE table_schema='public' AND table_type='BASE TABLE';
  IF v <> 50 THEN RAISE EXCEPTION 'Expected 50 public tables including staging helper; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.prokind IN ('f','p');
  IF v <> 207 THEN RAISE EXCEPTION 'Expected 207 public functions including two staging helpers; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_policies WHERE schemaname='public';
  IF v <> 50 THEN RAISE EXCEPTION 'Expected 50 public RLS policies; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_indexes WHERE schemaname='public';
  IF v <> 132 THEN RAISE EXCEPTION 'Expected 132 public indexes; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_trigger t
   JOIN pg_class c ON c.oid=t.tgrelid
   JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND NOT t.tgisinternal;
  IF v <> 15 THEN RAISE EXCEPTION 'Expected 15 public triggers; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_constraint c
   JOIN pg_class r ON r.oid=c.conrelid
   JOIN pg_namespace n ON n.oid=r.relnamespace
   WHERE n.nspname='public';
  IF v <> 134 THEN RAISE EXCEPTION 'Expected 134 public constraints; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_class c
   JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public' AND c.relrowsecurity;
  IF v <> 50 THEN RAISE EXCEPTION 'Expected RLS enabled on 50 public tables; found %',v; END IF;

  SELECT md5(coalesce(string_agg(c.relname||'|'||a.attname||'|'||
    format_type(a.atttypid,a.atttypmod)||'|'||a.attnotnull::text||'|'||
    coalesce(pg_get_expr(d.adbin,d.adrelid),'')||'|'||a.attidentity::text||'|'||a.attgenerated::text,
    E'\n' ORDER BY c.relname,a.attname),''))
  INTO v_hash
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  JOIN pg_attribute a ON a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped
  LEFT JOIN pg_attrdef d ON d.adrelid=c.oid AND d.adnum=a.attnum
  WHERE n.nspname='public' AND c.relkind IN ('r','p') AND c.relname<>'staging_admin_key';
  IF v_hash <> '4385d9c5a44f3f7030bd66c5cbf7d1e2' THEN
    RAISE EXCEPTION 'Production application column definitions do not match the reviewed baseline';
  END IF;

  SELECT md5(coalesce(string_agg(p.proname||'|'||pg_get_function_identity_arguments(p.oid)||'|'||
    pg_get_functiondef(p.oid), E'\n' ORDER BY p.proname,pg_get_function_identity_arguments(p.oid)),''))
  INTO v_hash
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prokind IN ('f','p')
    AND p.proname NOT IN ('_admin_assert','admin_reset_recovery_code');
  IF v_hash <> 'd226c4f9d841a23375c24215480289f4' THEN
    RAISE EXCEPTION 'Imported production function definitions do not match';
  END IF;

  SELECT md5(coalesce(string_agg(p.proname||'|'||pg_get_function_identity_arguments(p.oid)||'|'||
    (SELECT coalesce(string_agg(coalesce(gr.rolname,'PUBLIC')||':'||x.privilege_type||':'||x.is_grantable::text,','
      ORDER BY coalesce(gr.rolname,'PUBLIC'),x.privilege_type,x.is_grantable),'')
     FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x
     LEFT JOIN pg_roles gr ON gr.oid=x.grantee),
    E'\n' ORDER BY p.proname,pg_get_function_identity_arguments(p.oid)),''))
  INTO v_hash
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prokind IN ('f','p')
    AND p.proname NOT IN ('_admin_assert','admin_reset_recovery_code');
  IF v_hash <> '515b3ec68560db3e6197f3c39610c741' THEN
    RAISE EXCEPTION 'Imported production function grants do not match';
  END IF;

  SELECT md5(coalesce(string_agg(c.relname||'|'||
    (SELECT coalesce(string_agg(coalesce(gr.rolname,'PUBLIC')||':'||x.privilege_type||':'||x.is_grantable::text,','
      ORDER BY coalesce(gr.rolname,'PUBLIC'),x.privilege_type,x.is_grantable),'')
     FROM aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) x
     LEFT JOIN pg_roles gr ON gr.oid=x.grantee),
    E'\n' ORDER BY c.relname),''))
  INTO v_hash
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relkind IN ('r','p') AND c.relname<>'staging_admin_key';
  IF v_hash <> 'bb9c2d9f732d2045533dab3c9523e97f' THEN
    RAISE EXCEPTION 'Imported production table grants do not match';
  END IF;

  SELECT count(*) INTO v FROM storage.buckets;
  IF v <> 4 THEN RAISE EXCEPTION 'Expected four storage buckets; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_policies WHERE schemaname='storage';
  IF v <> 16 THEN RAISE EXCEPTION 'Expected 16 Storage policies; found %',v; END IF;

  SELECT count(*) INTO v FROM pg_publication_tables
   WHERE pubname='supabase_realtime' AND schemaname='public';
  IF v <> 8 THEN RAISE EXCEPTION 'Expected eight app tables in supabase_realtime; found %',v; END IF;

  RAISE NOTICE 'PASS: staging application schema, columns, grants, functions, RLS, Storage and Realtime match the reviewed production baseline';
END
$verify$;
