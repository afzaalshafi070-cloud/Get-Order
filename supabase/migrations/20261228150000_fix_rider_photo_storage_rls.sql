-- Rider photos: allow an authenticated rider to manage only their own folder.
-- rider_portal_sessions is intentionally RLS-deny-all, so the Storage policy
-- must use a narrow SECURITY DEFINER predicate rather than query that table
-- directly as the authenticated caller.

CREATE OR REPLACE FUNCTION public.rider_portal_can_manage_photo(p_rider_folder text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT auth.uid() IS NOT NULL
     AND nullif(btrim(coalesce(p_rider_folder, '')), '') IS NOT NULL
     AND EXISTS (
       SELECT 1
       FROM public.rider_portal_sessions ps
       WHERE ps.auth_user_id = auth.uid()
         AND ps.rider_id::text = p_rider_folder
         AND ps.revoked_at IS NULL
         AND ps.last_seen_at > now() - interval '30 days'
     );
$function$;

REVOKE ALL ON FUNCTION public.rider_portal_can_manage_photo(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rider_portal_can_manage_photo(text) TO authenticated, service_role;

DROP POLICY IF EXISTS rider_photo_upload ON storage.objects;
CREATE POLICY rider_photo_upload
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'rider-photos'
  AND public.rider_portal_can_manage_photo((storage.foldername(name))[1])
);

DROP POLICY IF EXISTS rider_photo_update ON storage.objects;
CREATE POLICY rider_photo_update
ON storage.objects
FOR UPDATE
TO authenticated
USING (
  bucket_id = 'rider-photos'
  AND public.rider_portal_can_manage_photo((storage.foldername(name))[1])
)
WITH CHECK (
  bucket_id = 'rider-photos'
  AND public.rider_portal_can_manage_photo((storage.foldername(name))[1])
);

DROP POLICY IF EXISTS rider_photo_delete ON storage.objects;
CREATE POLICY rider_photo_delete
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'rider-photos'
  AND public.rider_portal_can_manage_photo((storage.foldername(name))[1])
);
