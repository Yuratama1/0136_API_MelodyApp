\set ON_ERROR_STOP on

-- Runs only against the disposable database created by
-- scripts/test-database-foundation.sh. Every fixture is rolled back.
BEGIN;

CREATE FUNCTION pg_temp.assert_true(test_name text, condition boolean)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF condition IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'FAIL: %', test_name;
    END IF;
    RAISE NOTICE 'PASS: %', test_name;
END;
$$;

CREATE FUNCTION pg_temp.assert_raises(
    test_name text,
    statement text,
    expected_state text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    actual_state text;
BEGIN
    BEGIN
        EXECUTE statement;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS actual_state = RETURNED_SQLSTATE;
        IF actual_state = ANY (string_to_array(expected_state, ',')) THEN
            RAISE NOTICE 'PASS: % (SQLSTATE %)', test_name, actual_state;
            RETURN;
        END IF;
        RAISE EXCEPTION 'FAIL: % expected SQLSTATE in %, got %',
            test_name, expected_state, actual_state;
    END;
    RAISE EXCEPTION 'FAIL: % expected SQLSTATE in %, but statement succeeded',
        test_name, expected_state;
END;
$$;

-- Catalog shape: nine tables and the complete T-12D column/nullability map.
SELECT pg_temp.assert_true(
    'nine baseline tables exist',
    (SELECT count(*) = 9
       FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relkind = 'r'
        AND c.relname = ANY (ARRAY[
          'users','songs','artists','albums','genres','playlists',
          'playlist_songs','favorites','play_history'
        ]))
);

WITH expected(table_name, column_name, is_nullable) AS (
    VALUES
      ('users','id',false), ('users','display_name',false), ('users','avatar',true), ('users','role',false), ('users','created_at',false),
      ('songs','id',false), ('songs','title',false), ('songs','artist_id',false), ('songs','album_id',true), ('songs','genre_id',true), ('songs','duration',false), ('songs','audio_path',false), ('songs','external_id',true), ('songs','created_at',false),
      ('artists','id',false), ('artists','name',false), ('artists','bio',true), ('artists','image_path',true),
      ('albums','id',false), ('albums','title',false), ('albums','artist_id',false), ('albums','release_year',true), ('albums','cover_path',true),
      ('genres','id',false), ('genres','name',false), ('genres','description',true),
      ('playlists','id',false), ('playlists','user_id',false), ('playlists','name',false), ('playlists','description',true), ('playlists','cover_path',true),
      ('playlist_songs','playlist_id',false), ('playlist_songs','song_id',false), ('playlist_songs','added_at',false), ('playlist_songs','position',false),
      ('favorites','user_id',false), ('favorites','song_id',false),
      ('play_history','id',false), ('play_history','user_id',false), ('play_history','song_id',false), ('play_history','played_at',false)
), actual AS (
    SELECT table_name, column_name, is_nullable = 'YES' AS is_nullable
      FROM information_schema.columns
     WHERE table_schema = 'public'
)
SELECT pg_temp.assert_true(
    'all 41 baseline columns and nullability match T-12D',
    (SELECT count(*) = 41 FROM expected)
    AND NOT EXISTS (
        SELECT 1 FROM expected e LEFT JOIN actual a USING (table_name, column_name)
         WHERE a.column_name IS NULL OR a.is_nullable <> e.is_nullable
    )
    AND NOT EXISTS (
        SELECT 1 FROM actual a LEFT JOIN expected e USING (table_name, column_name)
         WHERE e.column_name IS NULL
    )
);

-- Constraint inventory: assert the named PK, UNIQUE, CHECK and FK rules.
SELECT pg_temp.assert_true(
    'all required PK/UNIQUE/CHECK/FK constraints exist',
    NOT EXISTS (
      SELECT 1 FROM (VALUES
        ('users','users_pkey'), ('users','users_id_fkey'), ('users','users_role_check'),
        ('artists','artists_pkey'), ('genres','genres_pkey'),
        ('albums','albums_pkey'), ('albums','albums_id_artist_id_key'),
        ('albums','albums_artist_id_title_key'), ('albums','albums_artist_id_fkey'), ('albums','albums_release_year_check'),
        ('songs','songs_pkey'), ('songs','fk_songs_albums_artist'), ('songs','songs_artist_id_fkey'), ('songs','songs_genre_id_fkey'), ('songs','songs_duration_check'),
        ('playlists','playlists_pkey'), ('playlists','playlists_user_id_fkey'),
        ('playlist_songs','playlist_songs_pkey'), ('playlist_songs','playlist_songs_playlist_id_fkey'), ('playlist_songs','playlist_songs_song_id_fkey'), ('playlist_songs','playlist_songs_position_check'),
        ('favorites','favorites_pkey'), ('favorites','favorites_user_id_fkey'), ('favorites','favorites_song_id_fkey'),
        ('play_history','play_history_pkey'), ('play_history','play_history_user_id_fkey'), ('play_history','play_history_song_id_fkey')
      ) AS required(table_name, constraint_name)
      LEFT JOIN pg_constraint c
        ON c.conrelid = format('public.%I', required.table_name)::regclass
       AND c.conname = required.constraint_name
      WHERE c.oid IS NULL
    )
    AND EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='artists_name_lower_uidx')
    AND EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='genres_name_lower_uidx')
);

-- Confirm exact deletion actions and the column-targeted composite action.
SELECT pg_temp.assert_true(
    'foreign-key deletion actions match T-12E',
    (SELECT confdeltype='c' FROM pg_constraint WHERE conname='playlists_user_id_fkey')
    AND (SELECT confdeltype='c' FROM pg_constraint WHERE conname='favorites_user_id_fkey')
    AND (SELECT confdeltype='c' FROM pg_constraint WHERE conname='play_history_user_id_fkey')
    AND (SELECT confdeltype='c' FROM pg_constraint WHERE conname='playlist_songs_playlist_id_fkey')
    AND (SELECT confdeltype='c' FROM pg_constraint WHERE conname='playlist_songs_song_id_fkey')
    AND (SELECT confdeltype='c' FROM pg_constraint WHERE conname='favorites_song_id_fkey')
    AND (SELECT confdeltype='r' FROM pg_constraint WHERE conname='songs_artist_id_fkey')
    AND (SELECT confdeltype='r' FROM pg_constraint WHERE conname='albums_artist_id_fkey')
    AND (SELECT confdeltype='r' FROM pg_constraint WHERE conname='play_history_song_id_fkey')
    AND (SELECT confdeltype='n' FROM pg_constraint WHERE conname='songs_genre_id_fkey')
    AND (SELECT confdeltype='n' FROM pg_constraint WHERE conname='fk_songs_albums_artist')
    AND (SELECT confdelsetcols = ARRAY[ (SELECT attnum FROM pg_attribute WHERE attrelid='public.songs'::regclass AND attname='album_id') ]::smallint[]
           FROM pg_constraint WHERE conname='fk_songs_albums_artist')
);

-- Test fixtures, all inside this transaction and rolled back at the end.
INSERT INTO auth.users(id) VALUES
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002');
INSERT INTO public.users(id, display_name) VALUES
  ('00000000-0000-0000-0000-000000000001','Test User One'),
  ('00000000-0000-0000-0000-000000000002','Test User Two');
INSERT INTO public.artists(id,name) VALUES
  ('10000000-0000-0000-0000-000000000001','Melody Test Artist'),
  ('10000000-0000-0000-0000-000000000002','Other Test Artist'),
  ('10000000-0000-0000-0000-000000000003','Song Restrict Artist');
INSERT INTO public.genres(id,name) VALUES ('20000000-0000-0000-0000-000000000001','Melody Test Genre');
INSERT INTO public.albums(id,title,artist_id,release_year) VALUES
  ('30000000-0000-0000-0000-000000000001','Melody Test Album','10000000-0000-0000-0000-000000000001',2000);
INSERT INTO public.songs(id,title,artist_id,album_id,genre_id,duration,audio_path) VALUES
  ('40000000-0000-0000-0000-000000000001','Melody Test Song','10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',30000,'test/song.mp3'),
  ('40000000-0000-0000-0000-000000000002','Cascade Test Song','10000000-0000-0000-0000-000000000001',NULL,NULL,30000,'test/cascade.mp3'),
  ('40000000-0000-0000-0000-000000000003','History Test Song','10000000-0000-0000-0000-000000000001',NULL,NULL,30000,'test/history.mp3'),
  ('40000000-0000-0000-0000-000000000004','Artist Restrict Song','10000000-0000-0000-0000-000000000003',NULL,NULL,30000,'test/artist-restrict.mp3');
INSERT INTO public.playlists(id,user_id,name) VALUES
  ('50000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','Test Playlist'),
  ('50000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','User Cascade Playlist');
INSERT INTO public.playlist_songs(playlist_id,song_id,position) VALUES
  ('50000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',1),
  ('50000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002',2),
  ('50000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000003',1);
INSERT INTO public.favorites(user_id,song_id) VALUES
  ('00000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000003');
INSERT INTO public.play_history(user_id,song_id) VALUES
  ('00000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000003');

-- CHECK, NOT NULL, case-insensitive UNIQUE, composite UNIQUE and PK.
SELECT pg_temp.assert_raises('users role CHECK rejects unknown role', $$UPDATE public.users SET role='owner' WHERE id='00000000-0000-0000-0000-000000000001'$$, '23514');
SELECT pg_temp.assert_raises('songs duration CHECK rejects zero', $$INSERT INTO public.songs(id,title,artist_id,duration,audio_path) VALUES ('40000000-0000-0000-0000-000000000011','bad','10000000-0000-0000-0000-000000000001',0,'x')$$, '23514');
SELECT pg_temp.assert_raises('albums release_year CHECK rejects 1899', $$INSERT INTO public.albums(id,title,artist_id,release_year) VALUES ('30000000-0000-0000-0000-000000000011','bad','10000000-0000-0000-0000-000000000001',1899)$$, '23514');
SELECT pg_temp.assert_raises('playlist position CHECK rejects zero', $$INSERT INTO public.playlist_songs(playlist_id,song_id,position) VALUES ('50000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003',0)$$, '23514');
SELECT pg_temp.assert_raises('users display_name NOT NULL', $$INSERT INTO public.users(id,display_name) VALUES ('00000000-0000-0000-0000-000000000003',NULL)$$, '23502');
SELECT pg_temp.assert_raises('artists name NOT NULL', $$INSERT INTO public.artists(id,name) VALUES ('10000000-0000-0000-0000-000000000011',NULL)$$, '23502');
SELECT pg_temp.assert_raises('genres name NOT NULL', $$INSERT INTO public.genres(id,name) VALUES ('20000000-0000-0000-0000-000000000011',NULL)$$, '23502');
SELECT pg_temp.assert_raises('albums title NOT NULL', $$INSERT INTO public.albums(id,title,artist_id) VALUES ('30000000-0000-0000-0000-000000000012',NULL,'10000000-0000-0000-0000-000000000001')$$, '23502');
SELECT pg_temp.assert_raises('songs title NOT NULL', $$INSERT INTO public.songs(id,title,artist_id,duration,audio_path) VALUES ('40000000-0000-0000-0000-000000000012',NULL,'10000000-0000-0000-0000-000000000001',1,'x')$$, '23502');
SELECT pg_temp.assert_raises('artists name case-insensitive unique', $$INSERT INTO public.artists(id,name) VALUES ('10000000-0000-0000-0000-000000000012','melody test artist')$$, '23505');
SELECT pg_temp.assert_raises('genres name case-insensitive unique', $$INSERT INTO public.genres(id,name) VALUES ('20000000-0000-0000-0000-000000000012','MELODY TEST GENRE')$$, '23505');
SELECT pg_temp.assert_raises('albums artist/title unique', $$INSERT INTO public.albums(id,title,artist_id) VALUES ('30000000-0000-0000-0000-000000000013','Melody Test Album','10000000-0000-0000-0000-000000000001')$$, '23505');
SELECT pg_temp.assert_raises('favorites composite PK unique', $$INSERT INTO public.favorites(user_id,song_id) VALUES ('00000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001')$$, '23505');
SELECT pg_temp.assert_raises('playlist_songs composite PK unique', $$INSERT INTO public.playlist_songs(playlist_id,song_id,position) VALUES ('50000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',9)$$, '23505');

-- FK and composite Artist–Song–Album integrity.
SELECT pg_temp.assert_raises('users id requires auth.users row', $$INSERT INTO public.users(id,display_name) VALUES ('00000000-0000-0000-0000-000000000099','No Auth Parent')$$, '23503');
SELECT pg_temp.assert_raises('albums artist FK rejects missing artist', $$INSERT INTO public.albums(id,title,artist_id) VALUES ('30000000-0000-0000-0000-000000000014','bad','10000000-0000-0000-0000-000000000099')$$, '23503');
SELECT pg_temp.assert_raises('songs artist FK rejects missing artist', $$INSERT INTO public.songs(id,title,artist_id,duration,audio_path) VALUES ('40000000-0000-0000-0000-000000000014','bad','10000000-0000-0000-0000-000000000099',1,'x')$$, '23503');
SELECT pg_temp.assert_raises('songs genre FK rejects missing genre', $$INSERT INTO public.songs(id,title,artist_id,genre_id,duration,audio_path) VALUES ('40000000-0000-0000-0000-000000000015','bad','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000099',1,'x')$$, '23503');
SELECT pg_temp.assert_raises('composite FK rejects album/artist mismatch', $$INSERT INTO public.songs(id,title,artist_id,album_id,duration,audio_path) VALUES ('40000000-0000-0000-0000-000000000016','bad','10000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',1,'x')$$, '23503');
SELECT pg_temp.assert_raises('playlist FK rejects missing owner', $$INSERT INTO public.playlists(id,user_id,name) VALUES ('50000000-0000-0000-0000-000000000099','00000000-0000-0000-0000-000000000099','bad')$$, '23503');
SELECT pg_temp.assert_raises('playlist_songs FK rejects missing song', $$INSERT INTO public.playlist_songs(playlist_id,song_id,position) VALUES ('50000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000099',1)$$, '23503');
SELECT pg_temp.assert_raises('favorites FK rejects missing song', $$INSERT INTO public.favorites(user_id,song_id) VALUES ('00000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000099')$$, '23503');
SELECT pg_temp.assert_raises('play_history FK rejects missing user', $$INSERT INTO public.play_history(user_id,song_id) VALUES ('00000000-0000-0000-0000-000000000099','40000000-0000-0000-0000-000000000001')$$, '23503');
SELECT pg_temp.assert_raises('playlist_songs FK rejects missing playlist', $$INSERT INTO public.playlist_songs(playlist_id,song_id,position) VALUES ('50000000-0000-0000-0000-000000000099','40000000-0000-0000-0000-000000000001',1)$$, '23503');
SELECT pg_temp.assert_raises('favorites FK rejects missing user', $$INSERT INTO public.favorites(user_id,song_id) VALUES ('00000000-0000-0000-0000-000000000099','40000000-0000-0000-0000-000000000001')$$, '23503');
SELECT pg_temp.assert_raises('play_history FK rejects missing song', $$INSERT INTO public.play_history(user_id,song_id) VALUES ('00000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000099')$$, '23503');

-- RESTRICT actions.
SELECT pg_temp.assert_raises('artist deletion is RESTRICT while album references it', $$DELETE FROM public.artists WHERE id='10000000-0000-0000-0000-000000000001'$$, '23503,23001');
SELECT pg_temp.assert_raises('artist deletion is RESTRICT while song references it', $$DELETE FROM public.artists WHERE id='10000000-0000-0000-0000-000000000003'$$, '23503,23001');
SELECT pg_temp.assert_raises('song deletion is RESTRICT while play_history references it', $$DELETE FROM public.songs WHERE id='40000000-0000-0000-0000-000000000003'$$, '23503,23001');

-- SET NULL: album action must clear only album_id; genre clears genre_id.
DELETE FROM public.albums WHERE id='30000000-0000-0000-0000-000000000001';
SELECT pg_temp.assert_true('album delete SET NULL preserves songs.artist_id',
    (SELECT album_id IS NULL AND artist_id='10000000-0000-0000-0000-000000000001' FROM public.songs WHERE id='40000000-0000-0000-0000-000000000001'));
DELETE FROM public.genres WHERE id='20000000-0000-0000-0000-000000000001';
SELECT pg_temp.assert_true('genre delete SET NULL clears songs.genre_id',
    (SELECT genre_id IS NULL FROM public.songs WHERE id='40000000-0000-0000-0000-000000000001'));

-- CASCADE: song -> playlist/favorite and playlist -> junction rows.
DELETE FROM public.playlists WHERE id='50000000-0000-0000-0000-000000000001';
SELECT pg_temp.assert_true('playlist delete CASCADE removes playlist_songs',
    NOT EXISTS (SELECT 1 FROM public.playlist_songs WHERE playlist_id='50000000-0000-0000-0000-000000000001'));
DELETE FROM public.songs WHERE id='40000000-0000-0000-0000-000000000002';
SELECT pg_temp.assert_true('song delete CASCADE removes favorites and playlist_songs',
    NOT EXISTS (SELECT 1 FROM public.favorites WHERE song_id='40000000-0000-0000-0000-000000000002')
    AND NOT EXISTS (SELECT 1 FROM public.playlist_songs WHERE song_id='40000000-0000-0000-0000-000000000002'));
DELETE FROM auth.users WHERE id='00000000-0000-0000-0000-000000000002';
SELECT pg_temp.assert_true('Auth user delete CASCADE removes profile and personal rows',
    NOT EXISTS (SELECT 1 FROM public.users WHERE id='00000000-0000-0000-0000-000000000002')
    AND NOT EXISTS (SELECT 1 FROM public.playlists WHERE user_id='00000000-0000-0000-0000-000000000002')
    AND NOT EXISTS (SELECT 1 FROM public.favorites WHERE user_id='00000000-0000-0000-0000-000000000002')
    AND NOT EXISTS (SELECT 1 FROM public.play_history WHERE user_id='00000000-0000-0000-0000-000000000002'));

ROLLBACK;
