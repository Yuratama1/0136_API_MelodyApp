-- T-15D: RLS and least-privilege grants for the nine Melody tables.
-- This is a one-time, versioned migration; do not manually reapply it.

BEGIN;

REVOKE ALL PRIVILEGES ON SCHEMA public FROM PUBLIC, anon;
REVOKE ALL PRIVILEGES ON SCHEMA public FROM authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;
REVOKE CREATE ON SCHEMA auth FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;

REVOKE ALL PRIVILEGES ON TABLE
    public.albums,
    public.artists,
    public.favorites,
    public.genres,
    public.play_history,
    public.playlist_songs,
    public.playlists,
    public.songs,
    public.users
FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES ON FUNCTION public.melody_handle_new_auth_user()
FROM PUBLIC, anon, authenticated;

ALTER TABLE public.albums ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.artists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.genres ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.play_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.playlist_songs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.playlists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.songs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

-- Catalog reads are available to authenticated users; catalog writes require
-- the trusted role stored in the caller's own public.users row.
GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.albums, public.artists, public.genres, public.songs
TO authenticated;

CREATE POLICY albums_authenticated_read
ON public.albums FOR SELECT TO authenticated USING (true);
CREATE POLICY albums_admin_write
ON public.albums FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'))
WITH CHECK (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'));

CREATE POLICY artists_authenticated_read
ON public.artists FOR SELECT TO authenticated USING (true);
CREATE POLICY artists_admin_write
ON public.artists FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'))
WITH CHECK (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'));

CREATE POLICY genres_authenticated_read
ON public.genres FOR SELECT TO authenticated USING (true);
CREATE POLICY genres_admin_write
ON public.genres FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'))
WITH CHECK (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'));

CREATE POLICY songs_authenticated_read
ON public.songs FOR SELECT TO authenticated USING (true);
CREATE POLICY songs_admin_write
ON public.songs FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'))
WITH CHECK (EXISTS (SELECT 1 FROM public.users u WHERE u.id = (SELECT auth.uid()) AND u.role = 'admin'));

-- Profiles: only the owner reads; D-21 permits column updates to display_name
-- and avatar only. Profile INSERT remains the T-15C trusted trigger path.
GRANT SELECT ON public.users TO authenticated;
GRANT UPDATE (display_name, avatar) ON public.users TO authenticated;

CREATE POLICY users_select_own
ON public.users FOR SELECT TO authenticated
USING (id = (SELECT auth.uid()));
CREATE POLICY users_update_own_profile
ON public.users FOR UPDATE TO authenticated
USING (id = (SELECT auth.uid()))
WITH CHECK (id = (SELECT auth.uid()));

-- Playlist ownership is checked on the row before and after updates.
GRANT SELECT, DELETE ON public.playlists TO authenticated;
GRANT INSERT (user_id, name, description, cover_path) ON public.playlists TO authenticated;
GRANT UPDATE (name, description, cover_path) ON public.playlists TO authenticated;

CREATE POLICY playlists_select_own
ON public.playlists FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()));
CREATE POLICY playlists_insert_own
ON public.playlists FOR INSERT TO authenticated
WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY playlists_update_own
ON public.playlists FOR UPDATE TO authenticated
USING (user_id = (SELECT auth.uid()))
WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY playlists_delete_own
ON public.playlists FOR DELETE TO authenticated
USING (user_id = (SELECT auth.uid()));

-- Junction access follows the parent playlist, including both UPDATE checks.
GRANT SELECT, DELETE ON public.playlist_songs TO authenticated;
GRANT INSERT (playlist_id, song_id, position) ON public.playlist_songs TO authenticated;
GRANT UPDATE (position) ON public.playlist_songs TO authenticated;

CREATE POLICY playlist_songs_select_owned_playlist
ON public.playlist_songs FOR SELECT TO authenticated
USING (EXISTS (
    SELECT 1 FROM public.playlists p
    WHERE p.id = playlist_songs.playlist_id AND p.user_id = (SELECT auth.uid())
));
CREATE POLICY playlist_songs_insert_owned_playlist
ON public.playlist_songs FOR INSERT TO authenticated
WITH CHECK (EXISTS (
    SELECT 1 FROM public.playlists p
    WHERE p.id = playlist_songs.playlist_id AND p.user_id = (SELECT auth.uid())
));
CREATE POLICY playlist_songs_update_owned_playlist
ON public.playlist_songs FOR UPDATE TO authenticated
USING (EXISTS (
    SELECT 1 FROM public.playlists p
    WHERE p.id = playlist_songs.playlist_id AND p.user_id = (SELECT auth.uid())
))
WITH CHECK (EXISTS (
    SELECT 1 FROM public.playlists p
    WHERE p.id = playlist_songs.playlist_id AND p.user_id = (SELECT auth.uid())
));
CREATE POLICY playlist_songs_delete_owned_playlist
ON public.playlist_songs FOR DELETE TO authenticated
USING (EXISTS (
    SELECT 1 FROM public.playlists p
    WHERE p.id = playlist_songs.playlist_id AND p.user_id = (SELECT auth.uid())
));

-- Favorites are mutable only by their owner; the composite key prevents duplicates.
GRANT SELECT, DELETE ON public.favorites TO authenticated;
GRANT INSERT (user_id, song_id) ON public.favorites TO authenticated;

CREATE POLICY favorites_select_own
ON public.favorites FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()));
CREATE POLICY favorites_insert_own
ON public.favorites FOR INSERT TO authenticated
WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY favorites_delete_own
ON public.favorites FOR DELETE TO authenticated
USING (user_id = (SELECT auth.uid()));

-- Play history is append-only through the application.
GRANT SELECT ON public.play_history TO authenticated;
GRANT INSERT (user_id, song_id) ON public.play_history TO authenticated;

CREATE POLICY play_history_select_own
ON public.play_history FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()));
CREATE POLICY play_history_insert_own
ON public.play_history FOR INSERT TO authenticated
WITH CHECK (user_id = (SELECT auth.uid()));

COMMIT;
