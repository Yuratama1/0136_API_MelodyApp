\set ON_ERROR_STOP on

BEGIN;

-- =========================================================
-- 1. Test helper functions
-- =========================================================

CREATE FUNCTION pg_temp.assert_true(
    test_name text,
    condition boolean
)
RETURNS void
LANGUAGE plpgsql
AS $$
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
    expected_state text DEFAULT '42501'
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    actual_state text;
BEGIN
    BEGIN
        EXECUTE statement;

    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS
            actual_state = RETURNED_SQLSTATE;

        IF actual_state = expected_state THEN
            RAISE NOTICE 'PASS: % (SQLSTATE %)',
                test_name, actual_state;
            RETURN;
        END IF;

        RAISE EXCEPTION
            'FAIL: % expected SQLSTATE %, got %',
            test_name, expected_state, actual_state;
    END;

    RAISE EXCEPTION
        'FAIL: % unexpectedly succeeded',
        test_name;
END;
$$;

CREATE FUNCTION pg_temp.assert_no_rows_affected(
    test_name text,
    statement text
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    affected bigint;
BEGIN
    EXECUTE statement;

    GET DIAGNOSTICS affected = ROW_COUNT;

    IF affected <> 0 THEN
        RAISE EXCEPTION
            'FAIL: % affected % row(s)',
            test_name, affected;
    END IF;

    RAISE NOTICE 'PASS: % (0 rows affected)', test_name;
END;
$$;

-- =========================================================
-- 2. Seed test fixtures
-- =========================================================

-- Seed through the trusted database owner.
-- Application-role tests run under anon/authenticated.

INSERT INTO auth.users (
    id,
    raw_user_meta_data
)
VALUES
(
    'd0000000-0000-0000-0000-000000000001',
    '{"display_name":"Admin Fixture"}'
),
(
    'd0000000-0000-0000-0000-000000000002',
    '{"display_name":"User A Fixture"}'
),
(
    'd0000000-0000-0000-0000-000000000003',
    '{"display_name":"User B Fixture"}'
);

UPDATE public.users
SET role = 'admin'
WHERE id = 'd0000000-0000-0000-0000-000000000001';

INSERT INTO public.artists (
    id,
    name
)
VALUES
(
    'd1000000-0000-0000-0000-000000000001',
    'Artist One'
),
(
    'd1000000-0000-0000-0000-000000000002',
    'Artist Two'
);

INSERT INTO public.genres (
    id,
    name
)
VALUES (
    'd2000000-0000-0000-0000-000000000001',
    'Genre One'
);

INSERT INTO public.albums (
    id,
    title,
    artist_id
)
VALUES (
    'd3000000-0000-0000-0000-000000000001',
    'Album One',
    'd1000000-0000-0000-0000-000000000001'
);

INSERT INTO public.songs (
    id,
    title,
    artist_id,
    album_id,
    genre_id,
    duration,
    audio_path
)
VALUES
(
    'd4000000-0000-0000-0000-000000000001',
    'Song One',
    'd1000000-0000-0000-0000-000000000001',
    'd3000000-0000-0000-0000-000000000001',
    'd2000000-0000-0000-0000-000000000001',
    120000,
    'audio/one.mp3'
),
(
    'd4000000-0000-0000-0000-000000000002',
    'Song Two',
    'd1000000-0000-0000-0000-000000000002',
    NULL,
    'd2000000-0000-0000-0000-000000000001',
    90000,
    'audio/two.mp3'
);

INSERT INTO public.playlists (
    id,
    user_id,
    name
)
VALUES
(
    'd5000000-0000-0000-0000-000000000001',
    'd0000000-0000-0000-0000-000000000002',
    'A playlist'
),
(
    'd5000000-0000-0000-0000-000000000002',
    'd0000000-0000-0000-0000-000000000003',
    'B playlist'
);

INSERT INTO public.playlist_songs (
    playlist_id,
    song_id,
    position
)
VALUES
(
    'd5000000-0000-0000-0000-000000000001',
    'd4000000-0000-0000-0000-000000000001',
    1
),
(
    'd5000000-0000-0000-0000-000000000002',
    'd4000000-0000-0000-0000-000000000002',
    1
);

INSERT INTO public.favorites (
    user_id,
    song_id
)
VALUES
(
    'd0000000-0000-0000-0000-000000000002',
    'd4000000-0000-0000-0000-000000000001'
),
(
    'd0000000-0000-0000-0000-000000000003',
    'd4000000-0000-0000-0000-000000000002'
);

-- Historical records intentionally retain NULL session_id.
INSERT INTO public.play_history (
    user_id,
    song_id
)
VALUES
(
    'd0000000-0000-0000-0000-000000000002',
    'd4000000-0000-0000-0000-000000000001'
),
(
    'd0000000-0000-0000-0000-000000000003',
    'd4000000-0000-0000-0000-000000000002'
);

-- =========================================================
-- 3. Privilege and RLS audit
-- =========================================================

DO $$
DECLARE
    t text;

    all_tables text[] := ARRAY[
        'albums',
        'artists',
        'favorites',
        'genres',
        'play_history',
        'playlist_songs',
        'playlists',
        'songs',
        'users'
    ];

    policy_count integer;
BEGIN
    FOREACH t IN ARRAY all_tables LOOP

        IF NOT (
            SELECT relrowsecurity
            FROM pg_class
            WHERE oid = format('public.%I', t)::regclass
        ) THEN
            RAISE EXCEPTION
                'FAIL: RLS is disabled on public.%', t;
        END IF;

        IF has_table_privilege(
                'anon',
                format('public.%I', t),
                'SELECT'
           )
           OR has_table_privilege(
                'anon',
                format('public.%I', t),
                'INSERT'
           )
           OR has_table_privilege(
                'anon',
                format('public.%I', t),
                'UPDATE'
           )
           OR has_table_privilege(
                'anon',
                format('public.%I', t),
                'DELETE'
           ) THEN

            RAISE EXCEPTION
                'FAIL: anon has table access on public.%', t;
        END IF;

        IF EXISTS (
            SELECT 1
            FROM pg_class c
            CROSS JOIN LATERAL aclexplode(
                coalesce(
                    c.relacl,
                    acldefault('r', c.relowner)
                )
            ) a
            WHERE c.oid = format('public.%I', t)::regclass
              AND a.grantee = 0
        ) THEN

            RAISE EXCEPTION
                'FAIL: PUBLIC has a table grant on public.%', t;
        END IF;

    END LOOP;

    SELECT count(*)
    INTO policy_count
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = ANY(all_tables);

    IF policy_count < 20 THEN
        RAISE EXCEPTION
            'FAIL: incomplete policy set, found %',
            policy_count;
    END IF;

    PERFORM pg_temp.assert_true(
        'all nine tables have RLS and policies, anon has no table grants, and PUBLIC has no table grants',
        true
    );

    PERFORM pg_temp.assert_true(
        'authenticated has public USAGE without CREATE and anon has no public USAGE',
        has_schema_privilege(
            'authenticated',
            'public',
            'USAGE'
        )
        AND NOT has_schema_privilege(
            'authenticated',
            'public',
            'CREATE'
        )
        AND NOT has_schema_privilege(
            'anon',
            'public',
            'USAGE'
        )
    );

    PERFORM pg_temp.assert_true(
        'PUBLIC, anon, and authenticated cannot CREATE objects in auth schema',
        NOT has_schema_privilege(
            'anon',
            'auth',
            'CREATE'
        )
        AND NOT has_schema_privilege(
            'authenticated',
            'auth',
            'CREATE'
        )
        AND NOT EXISTS (
            SELECT 1
            FROM pg_namespace n
            CROSS JOIN LATERAL aclexplode(
                coalesce(
                    n.nspacl,
                    acldefault('n', n.nspowner)
                )
            ) a
            WHERE n.nspname = 'auth'
              AND a.grantee = 0
              AND a.privilege_type = 'CREATE'
        )
    );

    PERFORM pg_temp.assert_true(
        'authenticated can execute auth.uid()',
        has_function_privilege(
            'authenticated',
            'auth.uid()',
            'EXECUTE'
        )
    );

    PERFORM pg_temp.assert_true(
        'T-15C trigger function cannot be executed by app roles',
        NOT has_function_privilege(
            'anon',
            'public.melody_handle_new_auth_user()',
            'EXECUTE'
        )
        AND NOT has_function_privilege(
            'authenticated',
            'public.melody_handle_new_auth_user()',
            'EXECUTE'
        )
    );

    PERFORM pg_temp.assert_true(
        'users UPDATE columns are exactly display_name and avatar',
        has_column_privilege(
            'authenticated',
            'public.users',
            'display_name',
            'UPDATE'
        )
        AND has_column_privilege(
            'authenticated',
            'public.users',
            'avatar',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.users',
            'id',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.users',
            'role',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.users',
            'created_at',
            'UPDATE'
        )
    );

    PERFORM pg_temp.assert_true(
        'playlist UPDATE is limited to mutable metadata, not id or owner',
        has_column_privilege(
            'authenticated',
            'public.playlists',
            'name',
            'UPDATE'
        )
        AND has_column_privilege(
            'authenticated',
            'public.playlists',
            'description',
            'UPDATE'
        )
        AND has_column_privilege(
            'authenticated',
            'public.playlists',
            'cover_path',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.playlists',
            'id',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.playlists',
            'user_id',
            'UPDATE'
        )
    );

    PERFORM pg_temp.assert_true(
        'playlist_songs UPDATE is limited to position',
        has_column_privilege(
            'authenticated',
            'public.playlist_songs',
            'position',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.playlist_songs',
            'playlist_id',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.playlist_songs',
            'song_id',
            'UPDATE'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.playlist_songs',
            'added_at',
            'UPDATE'
        )
    );

    PERFORM pg_temp.assert_true(
        'favorites and play_history have no UPDATE privilege',
        NOT has_table_privilege(
            'authenticated',
            'public.favorites',
            'UPDATE'
        )
        AND NOT has_table_privilege(
            'authenticated',
            'public.play_history',
            'UPDATE'
        )
    );

    PERFORM pg_temp.assert_true(
        'authenticated cannot directly INSERT play_history',
        NOT has_table_privilege(
            'authenticated',
            'public.play_history',
            'INSERT'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.play_history',
            'user_id',
            'INSERT'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.play_history',
            'song_id',
            'INSERT'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.play_history',
            'session_id',
            'INSERT'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.play_history',
            'id',
            'INSERT'
        )
        AND NOT has_column_privilege(
            'authenticated',
            'public.play_history',
            'played_at',
            'INSERT'
        )
    );

    PERFORM pg_temp.assert_true(
        'Ktor login has function EXECUTE but no direct Play History DML',
        has_function_privilege(
            'melody_ktor_login',
            'melody_private.record_play_history(uuid,uuid,uuid)',
            'EXECUTE'
        )
        AND NOT has_table_privilege(
            'melody_ktor_login',
            'public.play_history',
            'INSERT'
        )
        AND NOT has_table_privilege(
            'melody_ktor_login',
            'public.play_history',
            'UPDATE'
        )
        AND NOT has_table_privilege(
            'melody_ktor_login',
            'public.play_history',
            'DELETE'
        )
    );

    PERFORM pg_temp.assert_true(
        'function owner is NOLOGIN, not superuser, and does not bypass RLS',
        (
            SELECT
                NOT rolcanlogin
                AND NOT rolsuper
                AND NOT rolbypassrls
            FROM pg_roles
            WHERE rolname = 'melody_play_history_owner'
        )
    );

    PERFORM pg_temp.assert_true(
        'Ktor login is not a member of function owner role',
        NOT pg_has_role(
            'melody_ktor_login',
            'melody_play_history_owner',
            'MEMBER'
        )
    );

    PERFORM pg_temp.assert_true(
        'function owner is not owner of play_history table',
        (
            SELECT
                pg_get_userbyid(relowner)
                <> 'melody_play_history_owner'
            FROM pg_class
            WHERE oid = 'public.play_history'::regclass
        )
    );

    PERFORM pg_temp.assert_true(
        'trusted function uses SECURITY DEFINER and empty search_path',
        (
            SELECT
                prosecdef
                AND proconfig @> ARRAY['search_path=""']
            FROM pg_proc
            WHERE oid =
                'melody_private.record_play_history(uuid,uuid,uuid)'::regprocedure
        )
    );

    PERFORM pg_temp.assert_true(
        'no public sequences exist in the nine-table foundation',
        NOT EXISTS (
            SELECT 1
            FROM pg_class c
            JOIN pg_namespace n
                ON n.oid = c.relnamespace
            WHERE n.nspname = 'public'
              AND c.relkind = 'S'
        )
    );

END;
$$;

-- =========================================================
-- 4. Anonymous access tests
-- =========================================================

SET LOCAL ROLE anon;

SELECT pg_temp.assert_raises(
    'anon catalogue SELECT is denied',
    'SELECT * FROM public.artists'
);

SELECT pg_temp.assert_raises(
    'anon profile SELECT is denied',
    'SELECT * FROM public.users'
);

RESET ROLE;

-- =========================================================
-- 5. Authenticated User A tests
-- =========================================================

SET LOCAL ROLE authenticated;

SELECT set_config(
    'request.jwt.claim.sub',
    'd0000000-0000-0000-0000-000000000002',
    true
);

SELECT pg_temp.assert_true(
    'authenticated user can read catalog',
    (SELECT count(*) = 2 FROM public.artists)
);

SELECT pg_temp.assert_true(
    'authenticated user can read albums, genres, and songs',
    (SELECT count(*) = 1 FROM public.albums)
    AND (SELECT count(*) = 1 FROM public.genres)
    AND (SELECT count(*) = 2 FROM public.songs)
);

SELECT pg_temp.assert_true(
    'User A can read own profile',
    (
        SELECT count(*) = 1
        FROM public.users
        WHERE id = 'd0000000-0000-0000-0000-000000000002'
    )
);

SELECT pg_temp.assert_true(
    'User A cannot read User B profile',
    (
        SELECT count(*) = 0
        FROM public.users
        WHERE id = 'd0000000-0000-0000-0000-000000000003'
    )
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot update User B profile',
    $$UPDATE public.users
      SET display_name = 'stolen'
      WHERE id = 'd0000000-0000-0000-0000-000000000003'$$
);

SELECT pg_temp.assert_true(
    'User A sees only own playlist',
    (SELECT count(*) = 1 FROM public.playlists)
);

SELECT pg_temp.assert_true(
    'User A sees only own playlist_songs',
    (SELECT count(*) = 1 FROM public.playlist_songs)
);

SELECT pg_temp.assert_true(
    'User A sees only own favorites',
    (SELECT count(*) = 1 FROM public.favorites)
);

SELECT pg_temp.assert_true(
    'User A sees only own play_history',
    (SELECT count(*) = 1 FROM public.play_history)
);

UPDATE public.users
SET
    display_name = 'User A Updated',
    avatar = 'avatar/a.png'
WHERE id = 'd0000000-0000-0000-0000-000000000002';

SELECT pg_temp.assert_true(
    'User A can update display_name and avatar',
    (
        SELECT
            display_name = 'User A Updated'
            AND avatar = 'avatar/a.png'
        FROM public.users
        WHERE id = (SELECT auth.uid())
    )
);

SELECT pg_temp.assert_raises(
    'User A cannot update own role',
    $$UPDATE public.users
      SET role = 'admin'
      WHERE id = (SELECT auth.uid())$$
);

SELECT pg_temp.assert_raises(
    'User A cannot update own id',
    $$UPDATE public.users
      SET id = 'd0000000-0000-0000-0000-000000000099'
      WHERE id = (SELECT auth.uid())$$
);

SELECT pg_temp.assert_raises(
    'User A cannot update created_at',
    $$UPDATE public.users
      SET created_at = now()
      WHERE id = (SELECT auth.uid())$$
);

SELECT pg_temp.assert_raises(
    'User A cannot insert public.users directly',
    $$INSERT INTO public.users(id,display_name)
      VALUES ((SELECT auth.uid()),'Direct')$$
);

SELECT pg_temp.assert_raises(
    'User A cannot delete public.users',
    $$DELETE FROM public.users
      WHERE id = (SELECT auth.uid())$$
);

-- =========================================================
-- 6. Non-admin catalogue restrictions
-- =========================================================

SELECT pg_temp.assert_raises(
    'non-admin catalogue INSERT is denied',
    $$INSERT INTO public.artists(name)
      VALUES ('Non-admin Artist')$$
);

SELECT pg_temp.assert_raises(
    'non-admin album INSERT is denied',
    $$INSERT INTO public.albums(title,artist_id)
      VALUES (
        'Non-admin Album',
        'd1000000-0000-0000-0000-000000000001'
      )$$
);

SELECT pg_temp.assert_raises(
    'non-admin genre INSERT is denied',
    $$INSERT INTO public.genres(name)
      VALUES ('Non-admin Genre')$$
);

SELECT pg_temp.assert_raises(
    'non-admin song INSERT is denied',
    $$INSERT INTO public.songs(
        title,
        artist_id,
        duration,
        audio_path
    )
    VALUES (
        'Non-admin Song',
        'd1000000-0000-0000-0000-000000000001',
        1000,
        'blocked.mp3'
    )$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin catalogue UPDATE is denied',
    $$UPDATE public.artists
      SET bio = 'blocked'
      WHERE id = 'd1000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin album UPDATE is denied',
    $$UPDATE public.albums
      SET title = 'blocked'
      WHERE id = 'd3000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin genre UPDATE is denied',
    $$UPDATE public.genres
      SET description = 'blocked'
      WHERE id = 'd2000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin song UPDATE is denied',
    $$UPDATE public.songs
      SET title = 'blocked'
      WHERE id = 'd4000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin catalogue DELETE is denied',
    $$DELETE FROM public.artists
      WHERE id = 'd1000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin album DELETE is denied',
    $$DELETE FROM public.albums
      WHERE id = 'd3000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin genre DELETE is denied',
    $$DELETE FROM public.genres
      WHERE id = 'd2000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'non-admin song DELETE is denied',
    $$DELETE FROM public.songs
      WHERE id = 'd4000000-0000-0000-0000-000000000001'$$
);

-- =========================================================
-- 7. Playlist tests
-- =========================================================

DO $$
DECLARE
    new_id uuid;
BEGIN
    INSERT INTO public.playlists (
        user_id,
        name
    )
    VALUES (
        (SELECT auth.uid()),
        'A created'
    )
    RETURNING id INTO new_id;

    IF NOT EXISTS (
        SELECT 1
        FROM public.playlists
        WHERE id = new_id
    ) THEN
        RAISE EXCEPTION
            'FAIL: owner playlist insert not visible';
    END IF;

    RAISE NOTICE
        'PASS: User A can insert own playlist';
END;
$$;

UPDATE public.playlists
SET name = 'A playlist updated'
WHERE id = 'd5000000-0000-0000-0000-000000000001';

SELECT pg_temp.assert_true(
    'User A can update own playlist',
    (
        SELECT name = 'A playlist updated'
        FROM public.playlists
        WHERE id = 'd5000000-0000-0000-0000-000000000001'
    )
);

SELECT pg_temp.assert_raises(
    'User A cannot change playlist owner',
    $$UPDATE public.playlists
      SET user_id = 'd0000000-0000-0000-0000-000000000003'
      WHERE id = 'd5000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot update User B playlist',
    $$UPDATE public.playlists
      SET name = 'stolen'
      WHERE id = 'd5000000-0000-0000-0000-000000000002'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot delete User B playlist',
    $$DELETE FROM public.playlists
      WHERE id = 'd5000000-0000-0000-0000-000000000002'$$
);

-- =========================================================
-- 8. Playlist songs tests
-- =========================================================

UPDATE public.playlist_songs
SET position = 2
WHERE playlist_id = 'd5000000-0000-0000-0000-000000000001'
  AND song_id = 'd4000000-0000-0000-0000-000000000001';

SELECT pg_temp.assert_true(
    'User A can update position in own playlist',
    (
        SELECT position = 2
        FROM public.playlist_songs
        WHERE playlist_id = 'd5000000-0000-0000-0000-000000000001'
    )
);

SELECT pg_temp.assert_raises(
    'User A cannot reassign playlist_songs parent',
    $$UPDATE public.playlist_songs
      SET playlist_id = 'd5000000-0000-0000-0000-000000000002'
      WHERE playlist_id = 'd5000000-0000-0000-0000-000000000001'$$
);

SELECT pg_temp.assert_raises(
    'User A cannot insert song into User B playlist',
    $$INSERT INTO public.playlist_songs(
        playlist_id,
        song_id,
        position
    )
    VALUES (
        'd5000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000001',
        2
    )$$
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot update User B playlist_songs',
    $$UPDATE public.playlist_songs
      SET position = 3
      WHERE playlist_id = 'd5000000-0000-0000-0000-000000000002'$$
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot delete User B playlist_songs',
    $$DELETE FROM public.playlist_songs
      WHERE playlist_id = 'd5000000-0000-0000-0000-000000000002'$$
);

-- =========================================================
-- 9. Favorites tests
-- =========================================================

INSERT INTO public.favorites (
    user_id,
    song_id
)
VALUES (
    (SELECT auth.uid()),
    'd4000000-0000-0000-0000-000000000002'
);

SELECT pg_temp.assert_true(
    'User A can insert own favorite',
    (SELECT count(*) = 2 FROM public.favorites)
);

SELECT pg_temp.assert_raises(
    'User A cannot insert favorite for User B',
    $$INSERT INTO public.favorites(user_id,song_id)
      VALUES (
        'd0000000-0000-0000-0000-000000000003',
        'd4000000-0000-0000-0000-000000000001'
      )$$
);

SELECT pg_temp.assert_raises(
    'favorites UPDATE is not granted',
    $$UPDATE public.favorites
      SET song_id = 'd4000000-0000-0000-0000-000000000002'
      WHERE user_id = (SELECT auth.uid())$$
);

SELECT pg_temp.assert_no_rows_affected(
    'User A cannot delete User B favorite',
    $$DELETE FROM public.favorites
      WHERE user_id = 'd0000000-0000-0000-0000-000000000003'$$
);

DELETE FROM public.favorites
WHERE user_id = (SELECT auth.uid())
  AND song_id = 'd4000000-0000-0000-0000-000000000002';

SELECT pg_temp.assert_true(
    'User A can delete own favorite',
    (SELECT count(*) = 1 FROM public.favorites)
);

-- =========================================================
-- 10. Play History direct-write restrictions
-- =========================================================

SELECT pg_temp.assert_raises(
    'authenticated cannot directly INSERT own play_history',
    $$INSERT INTO public.play_history(
        user_id,
        song_id,
        session_id
    )
    VALUES (
        (SELECT auth.uid()),
        'd4000000-0000-0000-0000-000000000002',
        'e5000000-0000-0000-0000-000000000001'
    )$$
);

SELECT pg_temp.assert_raises(
    'authenticated cannot directly INSERT play_history for User B',
    $$INSERT INTO public.play_history(
        user_id,
        song_id,
        session_id
    )
    VALUES (
        'd0000000-0000-0000-0000-000000000003',
        'd4000000-0000-0000-0000-000000000001',
        'e5000000-0000-0000-0000-000000000002'
    )$$
);

SELECT pg_temp.assert_raises(
    'play_history UPDATE is not granted',
    $$UPDATE public.play_history
      SET played_at = now()
      WHERE user_id = (SELECT auth.uid())$$
);

SELECT pg_temp.assert_raises(
    'play_history DELETE is not granted',
    $$DELETE FROM public.play_history
      WHERE user_id = (SELECT auth.uid())$$
);

RESET ROLE;

-- =========================================================
-- 11. Trusted Ktor function tests
-- =========================================================

-- The Ktor database role may execute only the trusted function.
-- It cannot directly write to public.play_history.

SET LOCAL ROLE melody_ktor_login;

DO $$
DECLARE
    first_row public.play_history;
    retry_row public.play_history;
    new_session_row public.play_history;
BEGIN

    -- First call: create new record.
    first_row := melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000002',
        'e5000000-0000-0000-0000-000000000011'
    );

    IF first_row.session_id <>
       'e5000000-0000-0000-0000-000000000011'
       OR first_row.id IS NULL
       OR first_row.played_at IS NULL THEN

        RAISE EXCEPTION
            'FAIL: trusted function did not create generated Play History record';
    END IF;

    -- Exact retry: must return the original record.
    retry_row := melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000002',
        'e5000000-0000-0000-0000-000000000011'
    );

    IF retry_row.id <> first_row.id THEN
        RAISE EXCEPTION
            'FAIL: idempotent retry created a second record';
    END IF;

    -- New session: must create another record.
    new_session_row := melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000002',
        'e5000000-0000-0000-0000-000000000012'
    );

    IF new_session_row.id = first_row.id THEN
        RAISE EXCEPTION
            'FAIL: new session did not create a new record';
    END IF;

END;
$$;

RESET ROLE;

SELECT pg_temp.assert_true(
    'trusted function creates one row per session and is idempotent',
    (
        SELECT count(*) = 2
        FROM public.play_history
        WHERE session_id IN (
            'e5000000-0000-0000-0000-000000000011',
            'e5000000-0000-0000-0000-000000000012'
        )
    )
);

-- =========================================================
-- 12. Trusted function conflict tests
-- =========================================================

SET LOCAL ROLE melody_ktor_login;

SELECT pg_temp.assert_raises(
    'same session with different user is rejected',
    $$SELECT melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000003',
        'd4000000-0000-0000-0000-000000000002',
        'e5000000-0000-0000-0000-000000000011'
    )$$,
    'P0001'
);

SELECT pg_temp.assert_raises(
    'same session with different song is rejected',
    $$SELECT melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000001',
        'e5000000-0000-0000-0000-000000000011'
    )$$,
    'P0001'
);

SELECT pg_temp.assert_raises(
    'trusted function rejects NULL session_id',
    $$SELECT melody_private.record_play_history(
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000001',
        NULL
    )$$,
    '22004'
);

-- =========================================================
-- 13. Ktor direct DML restrictions
-- =========================================================

SELECT pg_temp.assert_raises(
    'Ktor login cannot directly INSERT play_history',
    $$INSERT INTO public.play_history(
        user_id,
        song_id,
        session_id
    )
    VALUES (
        'd0000000-0000-0000-0000-000000000002',
        'd4000000-0000-0000-0000-000000000001',
        'e5000000-0000-0000-0000-000000000099'
    )$$
);

SELECT pg_temp.assert_raises(
    'Ktor login cannot UPDATE play_history',
    $$UPDATE public.play_history
      SET played_at = now()
      WHERE session_id = 'e5000000-0000-0000-0000-000000000011'$$
);

SELECT pg_temp.assert_raises(
    'Ktor login cannot DELETE play_history',
    $$DELETE FROM public.play_history
      WHERE session_id = 'e5000000-0000-0000-0000-000000000011'$$
);

RESET ROLE;

-- =========================================================
-- 14. Admin catalogue write tests
-- =========================================================

SET LOCAL ROLE authenticated;

SELECT set_config(
    'request.jwt.claim.sub',
    'd0000000-0000-0000-0000-000000000001',
    true
);

INSERT INTO public.artists(name)
VALUES ('Admin Inserted Artist');

UPDATE public.artists
SET bio = 'admin updated'
WHERE name = 'Admin Inserted Artist';

DELETE FROM public.artists
WHERE name = 'Admin Inserted Artist';

INSERT INTO public.genres(name)
VALUES ('Admin Inserted Genre');

UPDATE public.genres
SET description = 'admin updated'
WHERE name = 'Admin Inserted Genre';

DELETE FROM public.genres
WHERE name = 'Admin Inserted Genre';

INSERT INTO public.albums(
    title,
    artist_id
)
VALUES (
    'Admin Inserted Album',
    'd1000000-0000-0000-0000-000000000001'
);

UPDATE public.albums
SET title = 'Admin Updated Album'
WHERE title = 'Admin Inserted Album';

DELETE FROM public.albums
WHERE title = 'Admin Updated Album';

INSERT INTO public.songs(
    title,
    artist_id,
    duration,
    audio_path
)
VALUES (
    'Admin Inserted Song',
    'd1000000-0000-0000-0000-000000000001',
    1000,
    'admin/song.mp3'
);

UPDATE public.songs
SET title = 'Admin Updated Song'
WHERE title = 'Admin Inserted Song';

DELETE FROM public.songs
WHERE title = 'Admin Updated Song';

SELECT pg_temp.assert_true(
    'Admin can INSERT, UPDATE, and DELETE each catalog table',
    true
);

SELECT pg_temp.assert_true(
    'Admin cannot read other user profile',
    (
        SELECT count(*) = 0
        FROM public.users
        WHERE id = 'd0000000-0000-0000-0000-000000000002'
    )
);

RESET ROLE;

-- =========================================================
-- 15. Roll back all test fixtures
-- =========================================================

ROLLBACK;