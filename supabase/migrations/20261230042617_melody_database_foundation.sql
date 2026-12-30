
-- ============================================================
-- Melody - T-15B Database Migration Foundation
-- Migration: 20261230042617_melody_database_foundation.sql
--
-- Strategy:
-- 1. Preserve existing albums and songs tables.
-- 2. Extend existing tables without dropping existing objects.
-- 3. Create the remaining baseline tables.
-- 4. Preserve the existing composite album-artist foreign key.
-- 5. RLS, Auth provisioning triggers, and Storage are handled
--    in their respective implementation stages.
-- ============================================================

BEGIN;

CREATE FUNCTION pg_temp.reconcile_key(p_table regclass, p_name text, p_kind "char", p_columns text[], p_definition text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    c pg_constraint%ROWTYPE;
    expected_columns smallint[];
BEGIN
    SELECT array_agg(a.attnum::smallint ORDER BY x.ord) INTO expected_columns
      FROM unnest(p_columns) WITH ORDINALITY x(col,ord)
      JOIN pg_attribute a ON a.attrelid=p_table AND a.attname=x.col AND NOT a.attisdropped;
    IF cardinality(expected_columns) IS DISTINCT FROM cardinality(p_columns) THEN
        RAISE EXCEPTION 'T-15B aborted: columns for constraint %.% are missing.',p_table,p_name;
    END IF;
    SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    IF NOT FOUND THEN
        EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I %s',p_table,p_name,p_definition);
        SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    END IF;
    IF c.contype IS DISTINCT FROM p_kind OR c.conkey IS DISTINCT FROM expected_columns
       OR (p_kind='p' AND NOT (SELECT indisprimary AND indisunique FROM pg_index WHERE indexrelid=c.conindid))
       OR (p_kind='u' AND NOT (SELECT indisunique AND NOT indisprimary FROM pg_index WHERE indexrelid=c.conindid)) THEN
        RAISE EXCEPTION 'T-15B aborted: constraint %.% has an incorrect type or ordered key definition.',p_table,p_name;
    END IF;
END;
$$;

CREATE FUNCTION pg_temp.reconcile_check(p_table regclass, p_name text, p_expression text, p_definition text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    c pg_constraint%ROWTYPE;
    actual_check text;
BEGIN
    SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    IF NOT FOUND THEN
        EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I %s',p_table,p_name,p_definition);
        SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    END IF;
    actual_check := pg_get_expr(c.conbin,c.conrelid);
    IF c.contype IS DISTINCT FROM 'c' OR actual_check IS DISTINCT FROM p_expression THEN
        RAISE EXCEPTION 'T-15B aborted: CHECK constraint %.% has incorrect expression: %.',p_table,p_name,actual_check;
    END IF;
END;
$$;

CREATE FUNCTION pg_temp.reconcile_fk(p_table regclass, p_name text, p_columns text[], p_parent regclass,
                                     p_parent_columns text[], p_delete "char", p_set_null text[], p_definition text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    c pg_constraint%ROWTYPE;
    child_cols smallint[];
    parent_cols smallint[];
    set_cols smallint[];
BEGIN
    SELECT array_agg(a.attnum::smallint ORDER BY x.ord) INTO child_cols
      FROM unnest(p_columns) WITH ORDINALITY x(col,ord)
      JOIN pg_attribute a ON a.attrelid=p_table AND a.attname=x.col AND NOT a.attisdropped;
    SELECT array_agg(a.attnum::smallint ORDER BY x.ord) INTO parent_cols
      FROM unnest(p_parent_columns) WITH ORDINALITY x(col,ord)
      JOIN pg_attribute a ON a.attrelid=p_parent AND a.attname=x.col AND NOT a.attisdropped;
    IF p_set_null IS NULL THEN set_cols := NULL; ELSE
      SELECT array_agg(a.attnum::smallint ORDER BY x.ord) INTO set_cols
        FROM unnest(p_set_null) WITH ORDINALITY x(col,ord)
        JOIN pg_attribute a ON a.attrelid=p_table AND a.attname=x.col AND NOT a.attisdropped;
    END IF;
    SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    IF NOT FOUND THEN
        EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I %s',p_table,p_name,p_definition);
        SELECT * INTO c FROM pg_constraint WHERE conrelid=p_table AND conname=p_name;
    END IF;
    IF c.contype IS DISTINCT FROM 'f' OR c.conkey IS DISTINCT FROM child_cols
       OR c.confrelid IS DISTINCT FROM p_parent OR c.confkey IS DISTINCT FROM parent_cols
       OR c.confdeltype IS DISTINCT FROM p_delete OR c.confdelsetcols IS DISTINCT FROM set_cols THEN
        RAISE EXCEPTION 'T-15B aborted: foreign key %.% has incorrect columns, target, or ON DELETE definition.',p_table,p_name;
    END IF;
END;
$$;

CREATE FUNCTION pg_temp.reconcile_not_null(p_table regclass, p_column text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    current_not_null boolean;
    has_null boolean;
BEGIN
    SELECT attnotnull INTO current_not_null FROM pg_attribute
     WHERE attrelid=p_table AND attname=p_column AND NOT attisdropped;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'T-15B aborted: required column %.% is missing.',p_table,p_column;
    END IF;
    IF current_not_null THEN RETURN; END IF;
    EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s WHERE %I IS NULL)',p_table,p_column) INTO has_null;
    IF has_null THEN
        RAISE EXCEPTION 'T-15B aborted: %.% contains NULL values and cannot meet the baseline NOT NULL requirement.',p_table,p_column;
    END IF;
    EXECUTE format('ALTER TABLE %s ALTER COLUMN %I SET NOT NULL',p_table,p_column);
END;
$$;

CREATE FUNCTION pg_temp.reconcile_unique_expression_index(p_table regclass,p_name text,p_expression text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    idx_oid oid;
    idx pg_index%ROWTYPE;
    idx_table regclass;
    access_method text;
BEGIN
    idx_table := to_regclass(format('public.%I',p_name));
    IF idx_table IS NULL THEN
        EXECUTE format('CREATE UNIQUE INDEX %I ON %s (%s)',p_name,p_table,p_expression);
        idx_table := to_regclass(format('public.%I',p_name));
    END IF;
    idx_oid := idx_table::oid;
    SELECT * INTO idx FROM pg_index WHERE indexrelid=idx_oid;
    SELECT am.amname INTO access_method FROM pg_class c JOIN pg_am am ON am.oid=c.relam WHERE c.oid=idx_oid;
    IF idx.indrelid IS DISTINCT FROM p_table OR NOT idx.indisunique OR NOT idx.indisvalid
       OR NOT idx.indisready OR NOT idx.indislive OR idx.indpred IS NOT NULL
       OR idx.indnkeyatts <> 1 OR idx.indnatts <> 1 OR access_method IS DISTINCT FROM 'btree'
       OR pg_get_indexdef(idx_oid,1,true) IS DISTINCT FROM p_expression THEN
        RAISE EXCEPTION 'T-15B aborted: unique index public.% has an incorrect table, expression, or index definition.',p_name;
    END IF;
END;
$$;

-- ============================================================
-- 1. CORE TABLES: USERS, ARTISTS, GENRES
-- ============================================================

CREATE TABLE IF NOT EXISTS public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    display_name TEXT NOT NULL,
    avatar TEXT,
    role TEXT NOT NULL DEFAULT 'user',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT users_role_check
        CHECK (role IN ('user', 'admin'))
);

CREATE TABLE IF NOT EXISTS public.artists (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    bio TEXT,
    image_path TEXT
);

CREATE TABLE IF NOT EXISTS public.genres (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT
);

-- Ensure parent keys exist before dependent tables are created.
SELECT pg_temp.reconcile_key('public.users','users_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.artists','artists_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.genres','genres_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');

-- Case-insensitive uniqueness for artist and genre names.
CREATE UNIQUE INDEX IF NOT EXISTS artists_name_lower_uidx
    ON public.artists (lower(name));

CREATE UNIQUE INDEX IF NOT EXISTS genres_name_lower_uidx
    ON public.genres (lower(name));

SELECT pg_temp.reconcile_unique_expression_index('public.artists','artists_name_lower_uidx','lower(name)');
SELECT pg_temp.reconcile_unique_expression_index('public.genres','genres_name_lower_uidx','lower(name)');


-- ============================================================
-- 2. ALBUMS
-- Preserve the existing table and extend missing columns.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.albums (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    artist_id UUID NOT NULL,
    release_year INTEGER,
    cover_path TEXT,

    CONSTRAINT albums_id_artist_id_key
        UNIQUE (id, artist_id),

    CONSTRAINT albums_artist_id_title_key
        UNIQUE (artist_id, title),

    CONSTRAINT albums_artist_id_fkey
        FOREIGN KEY (artist_id)
        REFERENCES public.artists(id)
        ON DELETE RESTRICT,

    CONSTRAINT albums_release_year_check
        CHECK (
            release_year IS NULL
            OR release_year BETWEEN 1900 AND 2100
        )
);

ALTER TABLE public.albums
    ADD COLUMN IF NOT EXISTS title TEXT,
    ADD COLUMN IF NOT EXISTS release_year INTEGER,
    ADD COLUMN IF NOT EXISTS cover_path TEXT;

ALTER TABLE public.albums
    ALTER COLUMN id SET DEFAULT gen_random_uuid();

-- Stop instead of inventing values if existing rows cannot
-- satisfy the newly required title column.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.albums
        WHERE title IS NULL
    ) THEN
        RAISE EXCEPTION
            'T-15B aborted: albums contains rows with NULL title. A data migration is required.';
    END IF;
END;
$$;

SELECT pg_temp.reconcile_key('public.albums','albums_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');

ALTER TABLE public.albums
    ALTER COLUMN title SET NOT NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_constraint c
        WHERE c.conrelid = 'public.albums'::regclass
          AND c.conname = 'albums_release_year_check'
          AND pg_get_expr(c.conbin, c.conrelid) IS DISTINCT FROM
              '((release_year IS NULL) OR ((release_year >= 1900) AND (release_year <= 2100)))'
    ) THEN
        RAISE EXCEPTION 'T-15B aborted: albums_release_year_check exists with a definition different from the approved 1900–2100 rule.';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.albums'::regclass
          AND conname = 'albums_id_artist_id_key'
    ) THEN
        ALTER TABLE public.albums
            ADD CONSTRAINT albums_id_artist_id_key
            UNIQUE (id, artist_id);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.albums'::regclass
          AND conname = 'albums_artist_id_title_key'
    ) THEN
        ALTER TABLE public.albums
            ADD CONSTRAINT albums_artist_id_title_key
            UNIQUE (artist_id, title);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.albums'::regclass
          AND conname = 'albums_artist_id_fkey'
    ) THEN
        ALTER TABLE public.albums
            ADD CONSTRAINT albums_artist_id_fkey
            FOREIGN KEY (artist_id)
            REFERENCES public.artists(id)
            ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.albums'::regclass
          AND conname = 'albums_release_year_check'
    ) THEN
        ALTER TABLE public.albums
            ADD CONSTRAINT albums_release_year_check
            CHECK (
                release_year IS NULL
                OR release_year BETWEEN 1900 AND 2100
            );
    END IF;
END;
$$;


-- ============================================================
-- 3. SONGS
-- Preserve existing columns and composite foreign key.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.songs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    artist_id UUID NOT NULL,
    album_id UUID,
    genre_id UUID,
    duration INTEGER NOT NULL,
    audio_path TEXT NOT NULL,
    external_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT songs_duration_check
        CHECK (duration > 0),

    CONSTRAINT fk_songs_albums_artist
        FOREIGN KEY (album_id, artist_id)
        REFERENCES public.albums(id, artist_id)
        ON DELETE SET NULL (album_id),

    CONSTRAINT songs_artist_id_fkey
        FOREIGN KEY (artist_id)
        REFERENCES public.artists(id)
        ON DELETE RESTRICT,

    CONSTRAINT songs_genre_id_fkey
        FOREIGN KEY (genre_id)
        REFERENCES public.genres(id)
        ON DELETE SET NULL
);

SELECT pg_temp.reconcile_key('public.songs','songs_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');

ALTER TABLE public.songs
    ADD COLUMN IF NOT EXISTS title TEXT,
    ADD COLUMN IF NOT EXISTS genre_id UUID,
    ADD COLUMN IF NOT EXISTS duration INTEGER,
    ADD COLUMN IF NOT EXISTS audio_path TEXT,
    ADD COLUMN IF NOT EXISTS external_id TEXT,
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now();

ALTER TABLE public.songs
    ALTER COLUMN id SET DEFAULT gen_random_uuid(),
    ALTER COLUMN created_at SET DEFAULT now();

-- Do not fabricate required song metadata for existing rows.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.songs
        WHERE title IS NULL
           OR duration IS NULL
           OR audio_path IS NULL
           OR created_at IS NULL
    ) THEN
        RAISE EXCEPTION
            'T-15B aborted: songs contains rows missing required values. An explicit data migration is required.';
    END IF;
END;
$$;

ALTER TABLE public.songs
    ALTER COLUMN title SET NOT NULL,
    ALTER COLUMN duration SET NOT NULL,
    ALTER COLUMN audio_path SET NOT NULL,
    ALTER COLUMN created_at SET NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.songs'::regclass
          AND conname = 'songs_duration_check'
    ) THEN
        ALTER TABLE public.songs
            ADD CONSTRAINT songs_duration_check
            CHECK (duration > 0);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.songs'::regclass
          AND conname = 'songs_artist_id_fkey'
    ) THEN
        ALTER TABLE public.songs
            ADD CONSTRAINT songs_artist_id_fkey
            FOREIGN KEY (artist_id)
            REFERENCES public.artists(id)
            ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.songs'::regclass
          AND conname = 'songs_genre_id_fkey'
    ) THEN
        ALTER TABLE public.songs
            ADD CONSTRAINT songs_genre_id_fkey
            FOREIGN KEY (genre_id)
            REFERENCES public.genres(id)
            ON DELETE SET NULL;
    END IF;

    -- Add the composite FK only if it does not already exist.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.songs'::regclass
          AND conname = 'fk_songs_albums_artist'
    ) THEN
        ALTER TABLE public.songs
            ADD CONSTRAINT fk_songs_albums_artist
            FOREIGN KEY (album_id, artist_id)
            REFERENCES public.albums(id, artist_id)
            ON DELETE SET NULL (album_id);
    END IF;
END;
$$;


-- ============================================================
-- 4. PLAYLISTS
-- ============================================================

CREATE TABLE IF NOT EXISTS public.playlists (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL,
    name TEXT NOT NULL,
    description TEXT,
    cover_path TEXT,

    CONSTRAINT playlists_user_id_fkey
        FOREIGN KEY (user_id)
        REFERENCES public.users(id)
        ON DELETE CASCADE
);

SELECT pg_temp.reconcile_key('public.playlists','playlists_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_fk('public.playlists','playlists_user_id_fkey',ARRAY['user_id'],'public.users',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE');


-- ============================================================
-- 5. PLAYLIST SONGS
-- ============================================================

CREATE TABLE IF NOT EXISTS public.playlist_songs (
    playlist_id UUID NOT NULL,
    song_id UUID NOT NULL,
    added_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    position INTEGER NOT NULL,

    CONSTRAINT playlist_songs_pkey
        PRIMARY KEY (playlist_id, song_id),

    CONSTRAINT playlist_songs_position_check
        CHECK (position > 0),

    CONSTRAINT playlist_songs_playlist_id_fkey
        FOREIGN KEY (playlist_id)
        REFERENCES public.playlists(id)
        ON DELETE CASCADE,

    CONSTRAINT playlist_songs_song_id_fkey
        FOREIGN KEY (song_id)
        REFERENCES public.songs(id)
        ON DELETE CASCADE
);


-- ============================================================
-- 6. FAVORITES
-- ============================================================

CREATE TABLE IF NOT EXISTS public.favorites (
    user_id UUID NOT NULL,
    song_id UUID NOT NULL,

    CONSTRAINT favorites_pkey
        PRIMARY KEY (user_id, song_id),

    CONSTRAINT favorites_user_id_fkey
        FOREIGN KEY (user_id)
        REFERENCES public.users(id)
        ON DELETE CASCADE,

    CONSTRAINT favorites_song_id_fkey
        FOREIGN KEY (song_id)
        REFERENCES public.songs(id)
        ON DELETE CASCADE
);


-- ============================================================
-- 7. PLAY HISTORY
-- ============================================================

CREATE TABLE IF NOT EXISTS public.play_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL,
    song_id UUID NOT NULL,
    played_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT play_history_user_id_fkey
        FOREIGN KEY (user_id)
        REFERENCES public.users(id)
        ON DELETE CASCADE,

    CONSTRAINT play_history_song_id_fkey
        FOREIGN KEY (song_id)
        REFERENCES public.songs(id)
        ON DELETE RESTRICT
);


-- ============================================================
-- END OF T-15B DATABASE FOUNDATION
--
-- Intentionally not included:
-- - RLS policies and grants
-- - Auth profile provisioning trigger
-- - Storage buckets and policies
-- - Additional query-driven indexes
-- - Application/backend integration
-- ============================================================

-- Group 1: exact primary-key and UNIQUE key reconciliation.
SELECT pg_temp.reconcile_key('public.users','users_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.artists','artists_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.genres','genres_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.albums','albums_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.albums','albums_id_artist_id_key','u',ARRAY['id','artist_id'],'UNIQUE (id, artist_id)');
SELECT pg_temp.reconcile_key('public.albums','albums_artist_id_title_key','u',ARRAY['artist_id','title'],'UNIQUE (artist_id, title)');
SELECT pg_temp.reconcile_key('public.songs','songs_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.playlists','playlists_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');
SELECT pg_temp.reconcile_key('public.playlist_songs','playlist_songs_pkey','p',ARRAY['playlist_id','song_id'],'PRIMARY KEY (playlist_id, song_id)');
SELECT pg_temp.reconcile_key('public.favorites','favorites_pkey','p',ARRAY['user_id','song_id'],'PRIMARY KEY (user_id, song_id)');
SELECT pg_temp.reconcile_key('public.play_history','play_history_pkey','p',ARRAY['id'],'PRIMARY KEY (id)');

-- Group 2: exact canonical CHECK expressions.
SELECT pg_temp.reconcile_check('public.users','users_role_check',
  $q$(role = ANY (ARRAY['user'::text, 'admin'::text]))$q$,$q$CHECK (role IN ('user', 'admin'))$q$);
SELECT pg_temp.reconcile_check('public.albums','albums_release_year_check',
  '((release_year IS NULL) OR ((release_year >= 1900) AND (release_year <= 2100)))',
  'CHECK (release_year IS NULL OR release_year BETWEEN 1900 AND 2100)');
SELECT pg_temp.reconcile_check('public.songs','songs_duration_check','(duration > 0)','CHECK (duration > 0)');
SELECT pg_temp.reconcile_check('public.playlist_songs','playlist_songs_position_check','("position" > 0)','CHECK (position > 0)');

-- Group 3: single-column foreign keys and deletion actions.
SELECT pg_temp.reconcile_fk('public.users','users_id_fkey',ARRAY['id'],'auth.users',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.albums','albums_artist_id_fkey',ARRAY['artist_id'],'public.artists',ARRAY['id'],'r',NULL,
  'FOREIGN KEY (artist_id) REFERENCES public.artists(id) ON DELETE RESTRICT');
SELECT pg_temp.reconcile_fk('public.songs','songs_artist_id_fkey',ARRAY['artist_id'],'public.artists',ARRAY['id'],'r',NULL,
  'FOREIGN KEY (artist_id) REFERENCES public.artists(id) ON DELETE RESTRICT');
SELECT pg_temp.reconcile_fk('public.songs','songs_genre_id_fkey',ARRAY['genre_id'],'public.genres',ARRAY['id'],'n',NULL,
  'FOREIGN KEY (genre_id) REFERENCES public.genres(id) ON DELETE SET NULL');
SELECT pg_temp.reconcile_fk('public.playlists','playlists_user_id_fkey',ARRAY['user_id'],'public.users',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.playlist_songs','playlist_songs_playlist_id_fkey',ARRAY['playlist_id'],'public.playlists',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (playlist_id) REFERENCES public.playlists(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.playlist_songs','playlist_songs_song_id_fkey',ARRAY['song_id'],'public.songs',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (song_id) REFERENCES public.songs(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.favorites','favorites_user_id_fkey',ARRAY['user_id'],'public.users',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.favorites','favorites_song_id_fkey',ARRAY['song_id'],'public.songs',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (song_id) REFERENCES public.songs(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.play_history','play_history_user_id_fkey',ARRAY['user_id'],'public.users',ARRAY['id'],'c',NULL,
  'FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE');
SELECT pg_temp.reconcile_fk('public.play_history','play_history_song_id_fkey',ARRAY['song_id'],'public.songs',ARRAY['id'],'r',NULL,
  'FOREIGN KEY (song_id) REFERENCES public.songs(id) ON DELETE RESTRICT');

-- Group 4: composite FK; validate ordered pair and targeted SET NULL column.
SELECT pg_temp.reconcile_fk('public.songs','fk_songs_albums_artist',ARRAY['album_id','artist_id'],
  'public.albums',ARRAY['id','artist_id'],'n',ARRAY['album_id'],
  'FOREIGN KEY (album_id, artist_id) REFERENCES public.albums(id, artist_id) ON DELETE SET NULL (album_id)');

-- Group 5: enforce baseline NOT NULL only after checking existing data.
SELECT pg_temp.reconcile_not_null('public.users','id');
SELECT pg_temp.reconcile_not_null('public.users','display_name');
SELECT pg_temp.reconcile_not_null('public.users','role');
SELECT pg_temp.reconcile_not_null('public.users','created_at');
SELECT pg_temp.reconcile_not_null('public.artists','id');
SELECT pg_temp.reconcile_not_null('public.artists','name');
SELECT pg_temp.reconcile_not_null('public.genres','id');
SELECT pg_temp.reconcile_not_null('public.genres','name');
SELECT pg_temp.reconcile_not_null('public.albums','id');
SELECT pg_temp.reconcile_not_null('public.albums','title');
SELECT pg_temp.reconcile_not_null('public.albums','artist_id');
SELECT pg_temp.reconcile_not_null('public.songs','id');
SELECT pg_temp.reconcile_not_null('public.songs','title');
SELECT pg_temp.reconcile_not_null('public.songs','artist_id');
SELECT pg_temp.reconcile_not_null('public.songs','duration');
SELECT pg_temp.reconcile_not_null('public.songs','audio_path');
SELECT pg_temp.reconcile_not_null('public.songs','created_at');
SELECT pg_temp.reconcile_not_null('public.playlists','id');
SELECT pg_temp.reconcile_not_null('public.playlists','user_id');
SELECT pg_temp.reconcile_not_null('public.playlists','name');
SELECT pg_temp.reconcile_not_null('public.playlist_songs','playlist_id');
SELECT pg_temp.reconcile_not_null('public.playlist_songs','song_id');
SELECT pg_temp.reconcile_not_null('public.playlist_songs','added_at');
SELECT pg_temp.reconcile_not_null('public.playlist_songs','position');
SELECT pg_temp.reconcile_not_null('public.favorites','user_id');
SELECT pg_temp.reconcile_not_null('public.favorites','song_id');
SELECT pg_temp.reconcile_not_null('public.play_history','id');
SELECT pg_temp.reconcile_not_null('public.play_history','user_id');
SELECT pg_temp.reconcile_not_null('public.play_history','song_id');
SELECT pg_temp.reconcile_not_null('public.play_history','played_at');

COMMIT;
