-- Restore production Storage bucket metadata and RLS policies into isolated staging only.
-- No storage.objects rows or uploaded files are copied. Do not run against production.
INSERT INTO storage.buckets (id, name, "public", file_size_limit, allowed_mime_types)
VALUES
('menu-photos', 'menu-photos', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']::text[]),
('payment-qr', 'payment-qr', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']::text[]),
('restaurant-logos', 'restaurant-logos', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']::text[]),
('rider-photos', 'rider-photos', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']::text[])
ON CONFLICT (id) DO NOTHING;

-- Storage object policies, copied as policy definitions only.
CREATE POLICY "Public logo read" ON storage."objects" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((bucket_id = 'restaurant-logos'::text));
CREATE POLICY "Public menu photo read" ON storage."objects" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((bucket_id = 'menu-photos'::text));
CREATE POLICY "Staff logo delete" ON storage."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'restaurant-logos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "Staff logo update" ON storage."objects" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (((bucket_id = 'restaurant-logos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END)) WITH CHECK (((bucket_id = 'restaurant-logos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "Staff logo upload" ON storage."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'restaurant-logos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "Staff menu photo delete" ON storage."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'menu-photos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "Staff menu photo update" ON storage."objects" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (((bucket_id = 'menu-photos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END)) WITH CHECK (((bucket_id = 'menu-photos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "Staff menu photo upload" ON storage."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'menu-photos'::text) AND
CASE
    WHEN ((storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'::text) THEN is_staff_for_session(((storage.foldername(name))[1])::uuid)
    ELSE false
END));
CREATE POLICY "payment_qr_public_read" ON storage."objects" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((bucket_id = 'payment-qr'::text));
CREATE POLICY "payment_qr_staff_delete" ON storage."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'payment-qr'::text) AND ((storage.foldername(name))[1] IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids))));
CREATE POLICY "payment_qr_staff_insert" ON storage."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'payment-qr'::text) AND ((storage.foldername(name))[1] IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids))));
CREATE POLICY "payment_qr_staff_update" ON storage."objects" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (((bucket_id = 'payment-qr'::text) AND ((storage.foldername(name))[1] IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids)))) WITH CHECK (((bucket_id = 'payment-qr'::text) AND ((storage.foldername(name))[1] IN ( SELECT _payment_staff_restaurant_ids() AS _payment_staff_restaurant_ids))));
CREATE POLICY "rider_photo_delete" ON storage."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'rider-photos'::text) AND (EXISTS ( SELECT 1
   FROM rider_portal_sessions ps
  WHERE ((ps.auth_user_id = auth.uid()) AND ((ps.rider_id)::text = (storage.foldername(objects.name))[1]) AND (ps.revoked_at IS NULL) AND (ps.last_seen_at > (now() - '30 days'::interval)))))));
CREATE POLICY "rider_photo_public_read" ON storage."objects" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((bucket_id = 'rider-photos'::text));
CREATE POLICY "rider_photo_update" ON storage."objects" AS PERMISSIVE FOR UPDATE TO "authenticated" USING (((bucket_id = 'rider-photos'::text) AND (EXISTS ( SELECT 1
   FROM rider_portal_sessions ps
  WHERE ((ps.auth_user_id = auth.uid()) AND ((ps.rider_id)::text = (storage.foldername(objects.name))[1]) AND (ps.revoked_at IS NULL) AND (ps.last_seen_at > (now() - '30 days'::interval))))))) WITH CHECK (((bucket_id = 'rider-photos'::text) AND (EXISTS ( SELECT 1
   FROM rider_portal_sessions ps
  WHERE ((ps.auth_user_id = auth.uid()) AND ((ps.rider_id)::text = (storage.foldername(objects.name))[1]) AND (ps.revoked_at IS NULL) AND (ps.last_seen_at > (now() - '30 days'::interval)))))));
CREATE POLICY "rider_photo_upload" ON storage."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'rider-photos'::text) AND (EXISTS ( SELECT 1
   FROM rider_portal_sessions ps
  WHERE ((ps.auth_user_id = auth.uid()) AND ((ps.rider_id)::text = (storage.foldername(objects.name))[1]) AND (ps.revoked_at IS NULL) AND (ps.last_seen_at > (now() - '30 days'::interval)))))));
