-- Enforce the approved D-16 display_name rules on every database write,
-- including direct PostgREST profile PATCH requests.
-- Existing invalid rows are never rewritten by this migration.

BEGIN;

DO $preflight$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.users AS u
        WHERE u.display_name IS NULL
           OR u.display_name IS DISTINCT FROM pg_catalog.regexp_replace(
                u.display_name,
                '^[[:space:]]+|[[:space:]]+$',
                '',
                'g'
              )
           OR pg_catalog.regexp_replace(
                u.display_name,
                '^[[:space:]]+|[[:space:]]+$',
                '',
                'g'
              ) ~ '[[:cntrl:]]'
           OR pg_catalog.char_length(pg_catalog.regexp_replace(
                u.display_name,
                '^[[:space:]]+|[[:space:]]+$',
                '',
                'g'
              )) NOT BETWEEN 3 AND 50
    ) THEN
        RAISE EXCEPTION
            'T-15C update validation aborted: existing public.users.display_name values violate the approved D-16 rule; no rows were changed.';
    END IF;
END;
$preflight$;

CREATE FUNCTION public.melody_normalize_profile_display_name()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
BEGIN
    IF NEW.display_name IS NULL THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile update failed: display_name is required.';
    END IF;

    NEW.display_name := pg_catalog.regexp_replace(
        NEW.display_name,
        '^[[:space:]]+|[[:space:]]+$',
        '',
        'g'
    );

    IF NEW.display_name ~ '[[:cntrl:]]' THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile update failed: display_name contains a control character.';
    END IF;

    IF pg_catalog.char_length(NEW.display_name) NOT BETWEEN 3 AND 50 THEN
        RAISE EXCEPTION USING
            ERRCODE = '22023',
            MESSAGE = 'Melody profile update failed: display_name must contain 3 to 50 characters after trimming whitespace.';
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TRIGGER melody_users_display_name_validate
BEFORE INSERT OR UPDATE OF display_name ON public.users
FOR EACH ROW
EXECUTE FUNCTION public.melody_normalize_profile_display_name();

REVOKE ALL ON FUNCTION public.melody_normalize_profile_display_name() FROM PUBLIC;

COMMIT;
