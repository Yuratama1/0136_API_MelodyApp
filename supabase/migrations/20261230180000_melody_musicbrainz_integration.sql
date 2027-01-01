
BEGIN;

-- =========================================================
-- MELODY T-15G
-- MusicBrainz Integration Infrastructure
-- =========================================================

CREATE SCHEMA IF NOT EXISTS melody_integration;

REVOKE ALL ON SCHEMA melody_integration FROM PUBLIC;
REVOKE ALL ON SCHEMA melody_integration FROM anon, authenticated;

CREATE EXTENSION IF NOT EXISTS pgmq;

-- ---------------------------------------------------------
-- 1. SEARCH JOBS AND GLOBAL RATE GATE
-- ---------------------------------------------------------

CREATE TABLE melody_integration.musicbrainz_jobs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    request_user_id UUID,
    entity_type TEXT NOT NULL
        CHECK (entity_type IN ('artist', 'release', 'recording')),

    search_query TEXT,
    external_id TEXT,

    status TEXT NOT NULL DEFAULT 'queued'
        CHECK (status IN (
            'queued',
            'processing',
            'completed',
            'failed',
            'rate_gate'
        )),

    result JSONB,
    error_code TEXT,
    error_message TEXT,

    attempts INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at TIMESTAMPTZ,

    -- Global worker coordination.
    lease_owner UUID,
    lease_until TIMESTAMPTZ,
    next_allowed_at TIMESTAMPTZ,

    CONSTRAINT musicbrainz_job_input_check
    CHECK (
        status = 'rate_gate'
        OR (
            (search_query IS NOT NULL AND length(trim(search_query)) > 0)
            OR external_id IS NOT NULL
        )
    )
);

-- One internal sentinel row coordinates the global rate gate.
INSERT INTO melody_integration.musicbrainz_jobs (
    id,
    entity_type,
    status,
    next_allowed_at
)
VALUES (
    '00000000-0000-0000-0000-000000000001',
    'artist',
    'rate_gate',
    now()
)
ON CONFLICT (id) DO NOTHING;

CREATE INDEX musicbrainz_jobs_status_created_idx
ON melody_integration.musicbrainz_jobs(status, created_at)
WHERE status <> 'rate_gate';

CREATE INDEX musicbrainz_jobs_user_created_idx
ON melody_integration.musicbrainz_jobs(request_user_id, created_at DESC)
WHERE request_user_id IS NOT NULL;

-- ---------------------------------------------------------
-- 2. SEARCH CACHE
-- ---------------------------------------------------------

CREATE TABLE melody_integration.musicbrainz_cache (
    cache_key TEXT PRIMARY KEY,
    entity_type TEXT NOT NULL
        CHECK (entity_type IN ('artist', 'release', 'recording')),
    response JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX musicbrainz_cache_expiry_idx
ON melody_integration.musicbrainz_cache(expires_at);

-- ---------------------------------------------------------
-- 3. ENABLE RLS
-- ---------------------------------------------------------

ALTER TABLE melody_integration.musicbrainz_jobs
ENABLE ROW LEVEL SECURITY;

ALTER TABLE melody_integration.musicbrainz_cache
ENABLE ROW LEVEL SECURITY;

-- No direct client access.
REVOKE ALL ON ALL TABLES IN SCHEMA melody_integration
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON ALL SEQUENCES IN SCHEMA melody_integration
FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------
-- 4. RATE GATE ACQUISITION
-- ---------------------------------------------------------

CREATE OR REPLACE FUNCTION melody_integration.acquire_rate_gate(
    p_owner UUID,
    p_lease_seconds INTEGER DEFAULT 30
)
RETURNS TABLE (
    acquired BOOLEAN,
    wait_until TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_now TIMESTAMPTZ := clock_timestamp();
    v_until TIMESTAMPTZ;
BEGIN
    UPDATE melody_integration.musicbrainz_jobs
    SET
        lease_owner = p_owner,
        lease_until = v_now + make_interval(secs => p_lease_seconds),
        updated_at = v_now
    WHERE id = '00000000-0000-0000-0000-000000000001'
      AND status = 'rate_gate'
      AND (
          lease_until IS NULL
          OR lease_until < v_now
      )
      AND (
          next_allowed_at IS NULL
          OR next_allowed_at <= v_now
      )
    RETURNING lease_until INTO v_until;

    IF v_until IS NOT NULL THEN
        RETURN QUERY SELECT TRUE, v_until;
    ELSE
        SELECT GREATEST(
            COALESCE(next_allowed_at, v_now),
            COALESCE(lease_until, v_now)
        )
        INTO v_until
        FROM melody_integration.musicbrainz_jobs
        WHERE id = '00000000-0000-0000-0000-000000000001';

        RETURN QUERY SELECT FALSE, v_until;
    END IF;
END;
$$;

-- ---------------------------------------------------------
-- 5. RELEASE RATE GATE
-- ---------------------------------------------------------

CREATE OR REPLACE FUNCTION melody_integration.release_rate_gate(
    p_owner UUID,
    p_interval_ms INTEGER DEFAULT 1100
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_updated INTEGER;
BEGIN
    UPDATE melody_integration.musicbrainz_jobs
    SET
        next_allowed_at =
            clock_timestamp()
            + make_interval(secs => p_interval_ms / 1000.0),
        lease_owner = NULL,
        lease_until = NULL,
        updated_at = clock_timestamp()
    WHERE id = '00000000-0000-0000-0000-000000000001'
      AND lease_owner = p_owner;

    GET DIAGNOSTICS v_updated = ROW_COUNT;

    RETURN v_updated = 1;
END;
$$;

-- ---------------------------------------------------------
-- 6. RELEASE GATE AFTER FAILURE
-- ---------------------------------------------------------

CREATE OR REPLACE FUNCTION melody_integration.release_rate_gate_after_failure(
    p_owner UUID,
    p_delay_ms INTEGER
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_updated INTEGER;
BEGIN
    UPDATE melody_integration.musicbrainz_jobs
    SET
        next_allowed_at =
            clock_timestamp()
            + make_interval(secs => p_delay_ms / 1000.0),
        lease_owner = NULL,
        lease_until = NULL,
        updated_at = clock_timestamp()
    WHERE id = '00000000-0000-0000-0000-000000000001'
      AND lease_owner = p_owner;

    GET DIAGNOSTICS v_updated = ROW_COUNT;

    RETURN v_updated = 1;
END;
$$;

-- ---------------------------------------------------------
-- 7. CREATE QUEUE
-- ---------------------------------------------------------

SELECT pgmq.create('melody_musicbrainz');

-- ---------------------------------------------------------
-- 8. PRIVILEGES
-- ---------------------------------------------------------

REVOKE ALL ON FUNCTION
melody_integration.acquire_rate_gate(UUID, INTEGER)
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION
melody_integration.release_rate_gate(UUID, INTEGER)
FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION
melody_integration.release_rate_gate_after_failure(UUID, INTEGER)
FROM PUBLIC, anon, authenticated;

COMMIT;
