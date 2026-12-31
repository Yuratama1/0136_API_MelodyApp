
\set ON_ERROR_STOP on

BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.assert_true(
    condition BOOLEAN,
    message TEXT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF condition IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'T-15E TEST FAILED: %', message;
    END IF;
END;
$$;

-- 1. Required schema
SELECT pg_temp.assert_true(
    to_regclass('storage.buckets') IS NOT NULL,
    'storage.buckets does not exist'
);

SELECT pg_temp.assert_true(
    to_regclass('storage.objects') IS NOT NULL,
    'storage.objects does not exist'
);

SELECT pg_temp.assert_true(
    to_regclass('public.users') IS NOT NULL,
    'public.users does not exist'
);

-- 2. RLS must be enabled
SELECT pg_temp.assert_true(
    (
        SELECT relrowsecurity
        FROM pg_class
        WHERE oid = 'storage.objects'::regclass
    ),
    'RLS is not enabled on storage.objects'
);

-- 3. Bucket configuration
SELECT pg_temp.assert_true(
    EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'catalog-audio'
          AND name = 'catalog-audio'
          AND public IS FALSE
          AND file_size_limit = 52428800
          AND allowed_mime_types =
              ARRAY['audio/mpeg', 'audio/wav']::text[]
    ),
    'catalog-audio configuration mismatch'
);

SELECT pg_temp.assert_true(
    EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'album-artwork'
          AND name = 'album-artwork'
          AND public IS TRUE
          AND file_size_limit = 5242880
          AND allowed_mime_types =
              ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
    ),
    'album-artwork configuration mismatch'
);

SELECT pg_temp.assert_true(
    EXISTS (
        SELECT 1
        FROM storage.buckets
        WHERE id = 'artist-images'
          AND name = 'artist-images'
          AND public IS TRUE
          AND file_size_limit = 5242880
          AND allowed_mime_types =
              ARRAY['image/jpeg', 'image/png', 'image/webp']::text[]
    ),
    'artist-images configuration mismatch'
);

-- 4. Expected policy inventory
CREATE TEMP TABLE expected_storage_policies (
    policy_name TEXT PRIMARY KEY,
    command_name TEXT NOT NULL,
    bucket_name TEXT NOT NULL,
    requires_admin BOOLEAN NOT NULL
) ON COMMIT DROP;

INSERT INTO expected_storage_policies VALUES
    ('melody_audio_authenticated_read', 'SELECT', 'catalog-audio', FALSE),
    ('melody_audio_admin_insert', 'INSERT', 'catalog-audio', TRUE),
    ('melody_audio_admin_update', 'UPDATE', 'catalog-audio', TRUE),
    ('melody_audio_admin_delete', 'DELETE', 'catalog-audio', TRUE),

    ('melody_album_artwork_admin_select', 'SELECT', 'album-artwork', TRUE),
    ('melody_album_artwork_admin_insert', 'INSERT', 'album-artwork', TRUE),
    ('melody_album_artwork_admin_update', 'UPDATE', 'album-artwork', TRUE),
    ('melody_album_artwork_admin_delete', 'DELETE', 'album-artwork', TRUE),

    ('melody_artist_images_admin_select', 'SELECT', 'artist-images', TRUE),
    ('melody_artist_images_admin_insert', 'INSERT', 'artist-images', TRUE),
    ('melody_artist_images_admin_update', 'UPDATE', 'artist-images', TRUE),
    ('melody_artist_images_admin_delete', 'DELETE', 'artist-images', TRUE);

SELECT pg_temp.assert_true(
    (SELECT COUNT(*) FROM expected_storage_policies) = 12,
    'Expected policy inventory is incorrect'
);

-- 5. Required policies must exist
SELECT pg_temp.assert_true(
    NOT EXISTS (
        SELECT 1
        FROM expected_storage_policies e
        LEFT JOIN pg_policies p
          ON p.schemaname = 'storage'
         AND p.tablename = 'objects'
         AND p.policyname = e.policy_name
        WHERE p.policyname IS NULL
    ),
    'One or more required Storage policies are missing'
);

-- 6. Policy command and role validation
SELECT pg_temp.assert_true(
    NOT EXISTS (
        SELECT 1
        FROM expected_storage_policies e
        JOIN pg_policies p
          ON p.schemaname = 'storage'
         AND p.tablename = 'objects'
         AND p.policyname = e.policy_name
        WHERE p.cmd <> e.command_name
           OR p.roles <> ARRAY['authenticated']::name[]
    ),
    'Policy command or target role mismatch'
);

-- 7. Bucket reference validation
SELECT pg_temp.assert_true(
    NOT EXISTS (
        SELECT 1
        FROM expected_storage_policies e
        JOIN pg_policies p
          ON p.schemaname = 'storage'
         AND p.tablename = 'objects'
         AND p.policyname = e.policy_name
        WHERE
            COALESCE(p.qual, '') NOT LIKE
                '%' || e.bucket_name || '%'
            AND
            COALESCE(p.with_check, '') NOT LIKE
                '%' || e.bucket_name || '%'
    ),
    'Policy does not reference its expected bucket'
);

-- 8. Admin authorization validation
SELECT pg_temp.assert_true(
    NOT EXISTS (
        SELECT 1
        FROM expected_storage_policies e
        JOIN pg_policies p
          ON p.schemaname = 'storage'
         AND p.tablename = 'objects'
         AND p.policyname = e.policy_name
        WHERE e.requires_admin
          AND (
              (
                  COALESCE(p.qual, '') || ' ' ||
                  COALESCE(p.with_check, '')
              ) NOT LIKE '%users%'
              OR
              (
                  COALESCE(p.qual, '') || ' ' ||
                  COALESCE(p.with_check, '')
              ) NOT LIKE '%admin%'
              OR
              (
                  COALESCE(p.qual, '') || ' ' ||
                  COALESCE(p.with_check, '')
              ) NOT LIKE '%auth.uid%'
          )
    ),
    'Admin policy is missing trusted public.users role verification'
);

-- 9. Audio authenticated read validation
SELECT pg_temp.assert_true(
    EXISTS (
        SELECT 1
        FROM pg_policies
        WHERE schemaname = 'storage'
          AND tablename = 'objects'
          AND policyname = 'melody_audio_authenticated_read'
          AND cmd = 'SELECT'
          AND roles = ARRAY['authenticated']::name[]
          AND qual LIKE '%catalog-audio%'
    ),
    'Authenticated audio read policy is invalid'
);

-- 10. Image bucket listing must not be public or anonymous
SELECT pg_temp.assert_true(
    NOT EXISTS (
        SELECT 1
        FROM pg_policies
        WHERE schemaname = 'storage'
          AND tablename = 'objects'
          AND cmd = 'SELECT'
          AND (
              'public'::name = ANY(roles)
              OR 'anon'::name = ANY(roles)
          )
          AND (
              COALESCE(qual, '') LIKE '%album-artwork%'
              OR COALESCE(qual, '') LIKE '%artist-images%'
          )
    ),
    'Unexpected public or anon SELECT policy found for image buckets'
);

-- 11. Summary
SELECT
    'T-15E STORAGE POLICY TESTS PASSED' AS result,
    3 AS verified_buckets,
    12 AS required_policies,
    'Metadata/configuration checks only' AS test_scope;

ROLLBACK;

-- Package 2 behavioral coverage. Existing inventory tests above are retained.
BEGIN;
CREATE FUNCTION pg_temp.require_true(ok boolean, label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label; END IF; RAISE NOTICE 'PASS: %',label;
END $$;
CREATE FUNCTION pg_temp.denied(stmt text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 BEGIN EXECUTE stmt; EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: direct write denied with 42501'; RETURN; END;
 RAISE EXCEPTION 'FAIL: direct write unexpectedly allowed';
END $$;
INSERT INTO auth.users(id,raw_user_meta_data) VALUES ('ac000000-0000-0000-0000-000000000001','{"display_name":"Storage Admin"}'),('ac000000-0000-0000-0000-000000000002','{"display_name":"Storage User"}');
UPDATE public.users SET role='admin' WHERE id='ac000000-0000-0000-0000-000000000001';
INSERT INTO storage.objects(bucket_id,name) VALUES ('catalog-audio','fixture.mp3'),('album-artwork','fixture.png');
SET LOCAL ROLE anon;
SELECT pg_temp.require_true((SELECT count(*)=0 FROM storage.objects WHERE bucket_id='catalog-audio'),'anon cannot SELECT private audio');
SELECT pg_temp.denied($q$INSERT INTO storage.objects(bucket_id,name) VALUES ('album-artwork','bypass.png')$q$);
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','ac000000-0000-0000-0000-000000000002',true);
SELECT set_config('fixture.storage_operation','object.get_authenticated',true);
SELECT pg_temp.require_true((SELECT count(*)=1 FROM storage.objects WHERE bucket_id='catalog-audio'),'authenticated audio SELECT succeeds');
SELECT set_config('fixture.storage_operation','object.sign',true);
SELECT pg_temp.require_true((SELECT count(*)=0 FROM storage.objects WHERE bucket_id='catalog-audio'),'direct client signing denied; Ktor controls expiry');
SELECT set_config('fixture.storage_operation','object.get_authenticated',true);
SELECT pg_temp.denied($q$INSERT INTO storage.objects(bucket_id,name) VALUES ('catalog-audio','bypass.mp3')$q$);
SELECT set_config('request.jwt.claim.sub','ac000000-0000-0000-0000-000000000001',true);
SELECT pg_temp.denied($q$INSERT INTO storage.objects(bucket_id,name) VALUES ('catalog-audio','admin-bypass.mp3')$q$);
DO $$ DECLARE n int; BEGIN
 UPDATE storage.objects SET name='bypass.mp3' WHERE bucket_id='catalog-audio'; GET DIAGNOSTICS n=ROW_COUNT; IF n<>0 THEN RAISE EXCEPTION 'FAIL: Admin bypass UPDATE'; END IF;
 DELETE FROM storage.objects WHERE bucket_id='catalog-audio'; GET DIAGNOSTICS n=ROW_COUNT; IF n<>0 THEN RAISE EXCEPTION 'FAIL: Admin bypass DELETE'; END IF;
 RAISE NOTICE 'PASS: restrictive gates block Admin direct mutation despite permissive legacy policies';
END $$;
RESET ROLE;
SELECT pg_temp.require_true(NOT has_column_privilege('melody_ktor_login','public.songs','audio_path','UPDATE'),'Play History role unchanged');
SELECT pg_temp.require_true(NOT has_column_privilege('melody_storage_login','public.users','display_name','SELECT') AND NOT has_column_privilege('melody_storage_login','public.users','role','UPDATE'),'Storage role cannot read personal names or escalate role');
SELECT pg_temp.require_true((SELECT public FROM storage.buckets WHERE id='album-artwork') AND (SELECT public FROM storage.buckets WHERE id='artist-images'),'public image bucket flags (HTTP delivery not tested here)');
ROLLBACK;
