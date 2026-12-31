\set ON_ERROR_STOP on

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

CREATE FUNCTION pg_temp.assert_signup_rejected(test_name text, user_id uuid, metadata jsonb)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    rejected boolean := false;
BEGIN
    BEGIN
        INSERT INTO auth.users (id, raw_user_meta_data)
        VALUES (user_id, metadata);
    EXCEPTION WHEN SQLSTATE '22023' THEN
        rejected := true;
    END;

    IF NOT rejected THEN
        RAISE EXCEPTION 'FAIL: % was not rejected with SQLSTATE 22023', test_name;
    END IF;
    IF EXISTS (SELECT 1 FROM auth.users WHERE id = user_id)
       OR EXISTS (SELECT 1 FROM public.users WHERE id = user_id) THEN
        RAISE EXCEPTION 'FAIL: % left an Auth or profile row after provisioning failure', test_name;
    END IF;
    RAISE NOTICE 'PASS: % (signup rejected; no Auth or profile row remains)', test_name;
END;
$$;

CREATE FUNCTION pg_temp.assert_profile_update_rejected(test_name text, user_id uuid, supplied_name text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    before_name text;
    rejected boolean := false;
BEGIN
    SELECT display_name INTO before_name FROM public.users WHERE id = user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'FAIL: % has no fixture profile', test_name;
    END IF;

    BEGIN
        UPDATE public.users SET display_name = supplied_name WHERE id = user_id;
    EXCEPTION WHEN SQLSTATE '22023' THEN
        rejected := true;
    END;

    IF NOT rejected THEN
        RAISE EXCEPTION 'FAIL: % was not rejected with SQLSTATE 22023', test_name;
    END IF;
    IF (SELECT display_name FROM public.users WHERE id = user_id) IS DISTINCT FROM before_name THEN
        RAISE EXCEPTION 'FAIL: % changed the stored profile after rejection', test_name;
    END IF;
    RAISE NOTICE 'PASS: % (update rejected; existing profile preserved)', test_name;
END;
$$;

DO $$
DECLARE
    auth_id uuid := 'a0000000-0000-0000-0000-000000000001';
BEGIN
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (auth_id, '{"display_name":"  Melody User  ","role":"admin"}'::jsonb);

    PERFORM pg_temp.assert_true(
        'profile is provisioned with the Auth UUID',
        EXISTS (SELECT 1 FROM public.users WHERE id = auth_id)
    );
    PERFORM pg_temp.assert_true(
        'display_name is trimmed and role is forced to user despite admin metadata',
        EXISTS (SELECT 1 FROM public.users WHERE id = auth_id AND display_name = 'Melody User' AND role = 'user')
    );
END;
$$;

DO $$
DECLARE
    auth_id uuid := 'a0000000-0000-0000-0000-000000000001';
BEGIN
    UPDATE public.users
       SET display_name = E'\tProfile Update ✓\n'
     WHERE id = auth_id;
    PERFORM pg_temp.assert_true(
        'direct profile update trims edge tab and newline and accepts Unicode punctuation',
        EXISTS (SELECT 1 FROM public.users WHERE id = auth_id AND display_name = 'Profile Update ✓')
    );
END;
$$;

SELECT pg_temp.assert_profile_update_rejected(
    'direct profile update rejects empty name after trimming',
    'a0000000-0000-0000-0000-000000000001',
    E' \t\n '
);
SELECT pg_temp.assert_profile_update_rejected(
    'direct profile update rejects fewer than 3 characters after trimming',
    'a0000000-0000-0000-0000-000000000001',
    E'  A\t '
);
SELECT pg_temp.assert_profile_update_rejected(
    'direct profile update rejects more than 50 characters after trimming',
    'a0000000-0000-0000-0000-000000000001',
    ' ' || repeat('x', 51) || ' '
);
SELECT pg_temp.assert_profile_update_rejected(
    'direct profile update rejects an internal newline',
    'a0000000-0000-0000-0000-000000000001',
    E'Profile\nUpdate'
);
SELECT pg_temp.assert_profile_update_rejected(
    'direct profile update rejects another control character',
    'a0000000-0000-0000-0000-000000000001',
    'Profile' || chr(1) || 'Update'
);

DO $$
DECLARE
    auth_id uuid := 'a0000000-0000-0000-0000-000000000002';
    supplied_name text := E' \tZoë 雪 —!\n ';
    expected_name text := 'Zoë 雪 —!';
BEGIN
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (auth_id, jsonb_build_object('display_name', supplied_name));
    PERFORM pg_temp.assert_true(
        'Unicode, spaces, punctuation, and surrounding whitespace are accepted and trimmed',
        EXISTS (SELECT 1 FROM public.users WHERE id = auth_id AND display_name = expected_name)
    );
END;
$$;

DO $$
DECLARE
    tab_id uuid := 'a0000000-0000-0000-0000-00000000000f';
    newline_id uuid := 'a0000000-0000-0000-0000-000000000010';
BEGIN
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (tab_id, jsonb_build_object('display_name', E'\tMelody\t'));
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (newline_id, jsonb_build_object('display_name', E'\nMelody\n'));

    PERFORM pg_temp.assert_true(
        'tab at both edges is trimmed before validation',
        EXISTS (SELECT 1 FROM public.users WHERE id = tab_id AND display_name = 'Melody')
    );
    PERFORM pg_temp.assert_true(
        'newline at both edges is trimmed before validation',
        EXISTS (SELECT 1 FROM public.users WHERE id = newline_id AND display_name = 'Melody')
    );
END;
$$;

DO $$
DECLARE
    min_id uuid := 'a0000000-0000-0000-0000-000000000009';
    max_id uuid := 'a0000000-0000-0000-0000-00000000000a';
BEGIN
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (min_id, jsonb_build_object('display_name', '  Zoë  '));
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (max_id, jsonb_build_object('display_name', repeat('雪', 50)));

    PERFORM pg_temp.assert_true(
        'minimum boundary accepts 3 Unicode characters after trimming',
        EXISTS (SELECT 1 FROM public.users WHERE id = min_id AND display_name = 'Zoë' AND char_length(display_name) = 3)
    );
    PERFORM pg_temp.assert_true(
        'maximum boundary accepts 50 Unicode characters',
        EXISTS (SELECT 1 FROM public.users WHERE id = max_id AND char_length(display_name) = 50)
    );
END;
$$;

DO $$
DECLARE
    auth_id uuid := 'a0000000-0000-0000-0000-00000000000b';
BEGIN
    INSERT INTO auth.users (id, raw_user_meta_data)
    VALUES (auth_id, '{"display_name":"O\u0027Brien, Jr. (Live)!"}'::jsonb);
    PERFORM pg_temp.assert_true(
        'common punctuation is accepted',
        EXISTS (SELECT 1 FROM public.users WHERE id = auth_id AND display_name = 'O''Brien, Jr. (Live)!')
    );
END;
$$;

DO $$
DECLARE
    function_row record;
    has_public_execute boolean;
BEGIN
    SELECT p.oid, p.proowner, p.prosecdef, p.proconfig
      INTO function_row
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname = 'melody_handle_new_auth_user'
       AND p.prorettype = 'trigger'::regtype;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'FAIL: provisioning trigger function is missing';
    END IF;
    SELECT EXISTS (
        SELECT 1
          FROM aclexplode(coalesce(
              (SELECT p.proacl FROM pg_proc p WHERE p.oid = function_row.oid),
              acldefault('f', function_row.proowner)
          )) AS a
         WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
    ) INTO has_public_execute;

    PERFORM pg_temp.assert_true(
        'trigger function is SECURITY DEFINER with empty search_path',
        function_row.prosecdef AND function_row.proconfig @> ARRAY['search_path=""']
    );
    PERFORM pg_temp.assert_true(
        'PUBLIC has no EXECUTE privilege on trigger function',
        NOT has_public_execute
    );
    PERFORM pg_temp.assert_true(
        'trusted function owner can insert into public.users',
        has_table_privilege(function_row.proowner, 'public.users', 'INSERT')
    );
END;
$$;

DO $$
DECLARE
    function_row record;
    has_public_execute boolean;
BEGIN
    SELECT p.oid, p.prosecdef, p.proconfig, p.proacl, p.proowner
      INTO function_row
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname = 'melody_normalize_profile_display_name'
       AND p.prorettype = 'trigger'::regtype;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'FAIL: profile update validation trigger function is missing';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM aclexplode(coalesce(function_row.proacl, acldefault('f', function_row.proowner))) AS a
        WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
    ) INTO has_public_execute;

    PERFORM pg_temp.assert_true(
        'profile update trigger is SECURITY INVOKER with empty search_path',
        NOT function_row.prosecdef AND function_row.proconfig @> ARRAY['search_path=""']
    );
    PERFORM pg_temp.assert_true(
        'PUBLIC has no EXECUTE privilege on profile update trigger function',
        NOT has_public_execute
    );
    PERFORM pg_temp.assert_true(
        'profile display_name trigger is attached to public.users',
        EXISTS (
            SELECT 1
            FROM pg_trigger t
            WHERE t.tgrelid = 'public.users'::regclass
              AND t.tgname = 'melody_users_display_name_validate'
              AND NOT t.tgisinternal
        )
    );
END;
$$;

SELECT pg_temp.assert_signup_rejected(
    'missing display_name is rejected',
    'a0000000-0000-0000-0000-000000000003',
    '{}'::jsonb
);
SELECT pg_temp.assert_signup_rejected(
    'non-string display_name is rejected',
    'a0000000-0000-0000-0000-000000000004',
    '{"display_name":{"value":"Melody"}}'::jsonb
);
SELECT pg_temp.assert_signup_rejected(
    'control character in display_name is rejected',
    'a0000000-0000-0000-0000-00000000000c',
    jsonb_build_object('display_name', 'Melody' || chr(1) || 'User')
);
SELECT pg_temp.assert_signup_rejected(
    'tab inside display_name is rejected',
    'a0000000-0000-0000-0000-00000000000d',
    jsonb_build_object('display_name', E'Me\tlody')
);
SELECT pg_temp.assert_signup_rejected(
    'newline inside display_name is rejected',
    'a0000000-0000-0000-0000-000000000011',
    jsonb_build_object('display_name', E'Me\nlody')
);
SELECT pg_temp.assert_signup_rejected(
    'empty display_name is rejected',
    'a0000000-0000-0000-0000-000000000005',
    '{"display_name":""}'::jsonb
);
SELECT pg_temp.assert_signup_rejected(
    'space-only display_name is rejected after trimming',
    'a0000000-0000-0000-0000-000000000006',
    '{"display_name":"     "}'::jsonb
);
SELECT pg_temp.assert_signup_rejected(
    'display_name shorter than 3 characters is rejected after trimming',
    'a0000000-0000-0000-0000-000000000007',
    '{"display_name":"  A  "}'::jsonb
);
SELECT pg_temp.assert_signup_rejected(
    'display_name longer than 50 characters is rejected after trimming',
    'a0000000-0000-0000-0000-000000000008',
    jsonb_build_object('display_name', ' ' || repeat('x', 51) || ' ')
);

ROLLBACK;
