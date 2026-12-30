
-- ============================================================
-- T-15D: Play History Trusted Recording
-- Purpose:
--   1. Require session_id for all new Play History records.
--   2. Prevent direct Play History writes by authenticated users.
--   3. Allow Ktor to record playback through a trusted function.
--   4. Make retries idempotent by globally unique session_id.
--
-- IMPORTANT:
--   Local implementation and testing only.
--   Do not deploy to Supabase Cloud without PM review.
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. Create dedicated database roles
-- ------------------------------------------------------------

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'melody_play_history_owner'
    ) THEN
        CREATE ROLE melody_play_history_owner NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'melody_ktor_login'
    ) THEN
        CREATE ROLE melody_ktor_login LOGIN;
    END IF;
END
$$;

-- ------------------------------------------------------------
-- 2. Add session_id
-- Historical records may remain NULL.
-- New records must be created through the trusted function.
-- ------------------------------------------------------------

ALTER TABLE public.play_history
ADD COLUMN IF NOT EXISTS session_id UUID;

CREATE UNIQUE INDEX IF NOT EXISTS
    play_history_session_id_unique
ON public.play_history (session_id)
WHERE session_id IS NOT NULL;

-- ------------------------------------------------------------
-- 3. Create private function schema
-- ------------------------------------------------------------

CREATE SCHEMA IF NOT EXISTS melody_private;

ALTER SCHEMA melody_private
OWNER TO melody_play_history_owner;

GRANT USAGE ON SCHEMA melody_private
TO melody_ktor_login;

GRANT USAGE ON SCHEMA public
TO melody_play_history_owner, melody_ktor_login;

-- ------------------------------------------------------------
-- 4. Grant minimum table privileges to function owner
-- ------------------------------------------------------------

GRANT SELECT, INSERT
ON public.play_history
TO melody_play_history_owner;

-- ------------------------------------------------------------
-- 5. Remove direct write privileges
-- ------------------------------------------------------------

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
ON public.play_history
FROM PUBLIC, anon, authenticated, melody_ktor_login;

REVOKE INSERT (user_id, song_id, session_id)
ON public.play_history
FROM PUBLIC, anon, authenticated, melody_ktor_login;

DROP POLICY IF EXISTS play_history_insert_own
ON public.play_history;

-- ------------------------------------------------------------
-- 6. RLS policies for the dedicated function owner
--
-- The function sets a transaction-local session ID.
-- SELECT policy only permits lookup of that session.
-- INSERT policy only permits inserting that session.
-- ------------------------------------------------------------

DROP POLICY IF EXISTS play_history_trusted_select
ON public.play_history;

CREATE POLICY play_history_trusted_select
ON public.play_history
FOR SELECT
TO melody_play_history_owner
USING (
    session_id =
    NULLIF(
        current_setting(
            'melody.play_history_session_id',
            true
        ),
        ''
    )::UUID
);

DROP POLICY IF EXISTS play_history_trusted_insert
ON public.play_history;

CREATE POLICY play_history_trusted_insert
ON public.play_history
FOR INSERT
TO melody_play_history_owner
WITH CHECK (
    session_id =
    NULLIF(
        current_setting(
            'melody.play_history_session_id',
            true
        ),
        ''
    )::UUID
);

-- ------------------------------------------------------------
-- 7. Create trusted recording function
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION
melody_private.record_play_history(
    p_user_id UUID,
    p_song_id UUID,
    p_session_id UUID
)
RETURNS public.play_history
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_record public.play_history;
BEGIN
    -- Session ID is mandatory for new records.
    IF p_session_id IS NULL THEN
        RAISE EXCEPTION
            'session_id must not be null'
            USING ERRCODE = '22004';
    END IF;

    IF p_user_id IS NULL OR p_song_id IS NULL THEN
        RAISE EXCEPTION
            'user_id and song_id must not be null'
            USING ERRCODE = '22004';
    END IF;

    -- Restrict RLS access to the requested session.
    PERFORM pg_catalog.set_config(
        'melody.play_history_session_id',
        p_session_id::TEXT,
        true
    );

    -- Attempt to create a new record.
    INSERT INTO public.play_history (
        user_id,
        song_id,
        session_id
    )
    VALUES (
        p_user_id,
        p_song_id,
        p_session_id
    )
    ON CONFLICT (session_id)
    WHERE session_id IS NOT NULL
    DO NOTHING
    RETURNING *
    INTO v_record;

    -- New record successfully inserted.
    IF FOUND THEN
        RETURN v_record;
    END IF;

    -- Existing session: retrieve the existing record.
    SELECT *
    INTO v_record
    FROM public.play_history
    WHERE session_id = p_session_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Play History record could not be retrieved after conflict'
            USING ERRCODE = '40001';
    END IF;

    -- Same session must refer to the same user and song.
    IF v_record.user_id <> p_user_id
       OR v_record.song_id <> p_song_id THEN
        RAISE EXCEPTION
            'session_id conflict: session belongs to another user or song'
            USING ERRCODE = 'P0001';
    END IF;

    -- Exact retry: return the existing record.
    RETURN v_record;
END;
$function$;

-- ------------------------------------------------------------
-- 8. Assign function ownership and restrict execution
-- ------------------------------------------------------------

ALTER FUNCTION melody_private.record_play_history(
    UUID,
    UUID,
    UUID
)
OWNER TO melody_play_history_owner;

REVOKE ALL
ON FUNCTION melody_private.record_play_history(
    UUID,
    UUID,
    UUID
)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE
ON FUNCTION melody_private.record_play_history(
    UUID,
    UUID,
    UUID
)
TO melody_ktor_login;

COMMIT;
