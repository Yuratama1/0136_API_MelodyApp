-- Melody - T-15C Auth profile provisioning
-- Creates public.users transactionally for each new Supabase Auth user.
-- Email confirmation remains governed by the approved Supabase Auth setting (D-10).

BEGIN;

CREATE FUNCTION public.melody_handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    raw_display_name text;
    clean_display_name text;
BEGIN
    IF NEW.raw_user_meta_data IS NULL
       OR jsonb_typeof(NEW.raw_user_meta_data -> 'display_name') IS DISTINCT FROM 'string' THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile provisioning failed: display_name must be a string.';
    END IF;

    raw_display_name := NEW.raw_user_meta_data ->> 'display_name';

    -- Trim leading/trailing whitespace first. Under the approved rule this
    -- includes spaces, tabs, and newlines at either edge.
    clean_display_name := regexp_replace(raw_display_name, '^[[:space:]]+|[[:space:]]+$', '', 'g');

    -- Any remaining control character is internal (including tab/newline)
    -- and is not valid in a display name.
    IF clean_display_name ~ '[[:cntrl:]]' THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile provisioning failed: display_name contains a control character.';
    END IF;

    -- PostgreSQL char_length counts encoded characters/code points, not bytes
    -- or user-perceived grapheme clusters. Combining sequences may count > 1.
    IF char_length(clean_display_name) NOT BETWEEN 3 AND 50 THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile provisioning failed: display_name must contain 3 to 50 characters after trimming whitespace.';
    END IF;

    INSERT INTO public.users (id, display_name, role)
    VALUES (NEW.id, clean_display_name, 'user');

    RETURN NEW;
END;
$function$;

CREATE TRIGGER melody_auth_user_profile_after_insert
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.melody_handle_new_auth_user();

REVOKE ALL ON FUNCTION public.melody_handle_new_auth_user() FROM PUBLIC;

COMMIT;
