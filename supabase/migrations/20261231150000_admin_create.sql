BEGIN;
-- Abort on pre-existing duplicate MBIDs. Never merge catalog rows.
CREATE UNIQUE INDEX songs_recording_mbid ON public.songs(lower(btrim(external_id)))
 WHERE btrim(external_id) ~* '^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$';

GRANT INSERT(id,name,description) ON public.genres TO melody_storage_login;
GRANT INSERT(id,name,bio,image_path) ON public.artists TO melody_storage_login;
GRANT INSERT(id,title,artist_id,release_year,cover_path) ON public.albums TO melody_storage_login;
GRANT INSERT(id,title,artist_id,album_id,genre_id,duration,audio_path,external_id) ON public.songs TO melody_storage_login;

DO $$
DECLARE tab text;
BEGIN
 FOREACH tab IN ARRAY ARRAY['artists','albums','genres','songs'] LOOP
  EXECUTE format($policy$
   CREATE POLICY storage_create_admin ON public.%I FOR INSERT TO melody_storage_login
   WITH CHECK (EXISTS (SELECT FROM public.users
     WHERE id=nullif(current_setting('melody.verified_user',true),'')::uuid AND role='admin'))
  $policy$,tab);
 END LOOP;
END $$;
COMMIT;
