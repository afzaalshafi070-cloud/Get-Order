-- Get Order: secure staff branding update
-- Apply once in Supabase SQL Editor.
create or replace function public.staff_update_branding(
  p_session_id uuid,
  p_tab_secret text,
  p_logo_url text,
  p_theme jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_logo text := nullif(trim(coalesce(p_logo_url, '')), '');
  v_theme jsonb := coalesce(p_theme, '{}'::jsonb);
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required. Please login again.';
  end if;
  if p_session_id is null or nullif(trim(coalesce(p_tab_secret, '')), '') is null then
    raise exception 'Staff session missing. Please login again.';
  end if;
  if v_logo is null or length(v_logo) > 2048 then
    raise exception 'Invalid logo URL.';
  end if;
  if jsonb_typeof(v_theme) <> 'object' then
    raise exception 'Invalid brand theme.';
  end if;

  -- Require the exact authenticated staff user and tab lease, still active.
  if not exists (
    select 1
      from public.staff_access sa
      join public.sessions s on s.id = sa.session_id
     where sa.session_id = p_session_id
       and sa.user_id = v_uid
       and sa.tab_secret = trim(p_tab_secret)
       and sa.last_seen_at > now() - interval '60 seconds'
       and s.is_active = true
  ) then
    raise exception 'Staff session expired. Logout and login again, then upload the logo.';
  end if;

  update public.sessions
     set logo_url = v_logo,
         theme = v_theme
   where id = p_session_id and is_active = true
   returning id into v_id;

  if v_id is null then
    raise exception 'Active restaurant session not found.';
  end if;

  return jsonb_build_object('id', v_id, 'logo_url', v_logo, 'theme', v_theme);
end;
$$;

revoke all on function public.staff_update_branding(uuid, text, text, jsonb) from public;
grant execute on function public.staff_update_branding(uuid, text, text, jsonb) to authenticated;
