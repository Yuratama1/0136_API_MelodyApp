-- Package 2 standalone migration. Supersedes the unapplied legacy Storage draft.
BEGIN;
DO $$ BEGIN
 IF to_regclass('storage.objects') IS NULL OR to_regclass('storage.buckets') IS NULL THEN
  RAISE EXCEPTION 'Storage managed schema required';
 END IF;
 IF to_regprocedure('storage.allow_any_operation(text[])') IS NULL THEN
  RAISE EXCEPTION 'Storage operation-aware helper required to prevent arbitrary client signed URL TTL';
 END IF;
 IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='storage.objects'::regclass) THEN
  RAISE EXCEPTION 'Storage objects RLS must already be enabled';
 END IF;
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='melody_storage_login') THEN
  RAISE EXCEPTION 'Role melody_storage_login already exists; inspect collision before applying';
 END IF;
 IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname LIKE 'melody_p2_%') THEN
  RAISE EXCEPTION 'Package 2 policy name collision; refusing replacement';
 END IF;
END $$;
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES
 ('catalog-audio','catalog-audio',false,52428800,ARRAY['audio/mpeg','audio/wav']),
 ('album-artwork','album-artwork',true,5242880,ARRAY['image/jpeg','image/png','image/webp']),
 ('artist-images','artist-images',true,5242880,ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT(id) DO NOTHING;
DO $$ DECLARE b record; BEGIN
 FOR b IN SELECT * FROM (VALUES
 ('catalog-audio',false,52428800::bigint,ARRAY['audio/mpeg','audio/wav']),
 ('album-artwork',true,5242880::bigint,ARRAY['image/jpeg','image/png','image/webp']),
 ('artist-images',true,5242880::bigint,ARRAY['image/jpeg','image/png','image/webp'])) v(id,pub,sz,mimes) LOOP
 IF NOT EXISTS (SELECT 1 FROM storage.buckets s WHERE s.id=b.id AND s.name=b.id AND s.public=b.pub AND s.file_size_limit=b.sz AND s.allowed_mime_types=b.mimes) THEN
  RAISE EXCEPTION 'Existing bucket configuration mismatch: %',b.id;
 END IF;
 END LOOP;
END $$;
-- Restrictive gates defeat even pre-existing permissive Admin upload policies.
-- Server credential is isolated in Ktor; no client can upload unvalidated bytes.
CREATE POLICY melody_p2_no_direct_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon,authenticated
 WITH CHECK (bucket_id NOT IN ('catalog-audio','album-artwork','artist-images'));
CREATE POLICY melody_p2_no_direct_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon,authenticated
 USING (bucket_id NOT IN ('catalog-audio','album-artwork','artist-images'))
 WITH CHECK (bucket_id NOT IN ('catalog-audio','album-artwork','artist-images'));
CREATE POLICY melody_p2_no_direct_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO anon,authenticated
 USING (bucket_id NOT IN ('catalog-audio','album-artwork','artist-images'));
CREATE POLICY melody_p2_anon_audio_gate ON storage.objects AS RESTRICTIVE FOR SELECT TO anon
 USING (bucket_id <> 'catalog-audio');
CREATE POLICY melody_p2_audio_read ON storage.objects FOR SELECT TO authenticated
 USING (bucket_id='catalog-audio' AND (SELECT auth.uid()) IS NOT NULL);
CREATE POLICY melody_p2_authenticated_audio_gate ON storage.objects AS RESTRICTIVE FOR SELECT TO authenticated
 USING (bucket_id<>'catalog-audio' OR ((SELECT auth.uid()) IS NOT NULL AND storage.allow_any_operation(ARRAY['object.get_authenticated','object.get_authenticated_info'])));
CREATE ROLE melody_storage_login LOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION NOINHERIT;
GRANT USAGE ON SCHEMA public TO melody_storage_login;
GRANT SELECT(id,role) ON public.users TO melody_storage_login;
CREATE POLICY melody_p2_role_lookup ON public.users FOR SELECT TO melody_storage_login USING(true);
GRANT SELECT(id,audio_path), UPDATE(audio_path) ON public.songs TO melody_storage_login;
GRANT SELECT(id,cover_path), UPDATE(cover_path) ON public.albums TO melody_storage_login;
GRANT SELECT(id,image_path), UPDATE(image_path) ON public.artists TO melody_storage_login;
CREATE POLICY melody_p2_song_read ON public.songs FOR SELECT TO melody_storage_login USING(true);
CREATE POLICY melody_p2_album_read ON public.albums FOR SELECT TO melody_storage_login USING(true);
CREATE POLICY melody_p2_artist_read ON public.artists FOR SELECT TO melody_storage_login USING(true);
CREATE POLICY melody_p2_song_reference ON public.songs FOR UPDATE TO melody_storage_login USING(true)
 WITH CHECK(audio_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(mp3|wav)$');
CREATE POLICY melody_p2_album_reference ON public.albums FOR UPDATE TO melody_storage_login USING(true)
 WITH CHECK(cover_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$');
CREATE POLICY melody_p2_artist_reference ON public.artists FOR UPDATE TO melody_storage_login USING(true)
 WITH CHECK(image_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$');
COMMIT;
