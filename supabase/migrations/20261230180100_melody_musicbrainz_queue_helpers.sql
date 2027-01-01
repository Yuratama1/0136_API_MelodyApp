BEGIN;

-- Supabase Edge Functions call these wrappers with service_role. Keep queue
-- access server-side; anon/authenticated clients must never read or mutate it.

CREATE OR REPLACE FUNCTION public.send_musicbrainz_job(p_job_id UUID)
RETURNS BIGINT
LANGUAGE SQL
SECURITY DEFINER
SET search_path = ''
AS $function$
    SELECT pgmq.send('melody_musicbrainz', jsonb_build_object('job_id', p_job_id));
$function$;

CREATE OR REPLACE FUNCTION public.send_musicbrainz_job_delayed(
    p_job_id UUID,
    p_delay_seconds INTEGER
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
    IF p_delay_seconds < 0 OR p_delay_seconds > 3600 THEN
        RAISE EXCEPTION 'delay out of range' USING ERRCODE = '22023';
    END IF;
    RETURN pgmq.send(
        'melody_musicbrainz',
        jsonb_build_object('job_id', p_job_id),
        p_delay_seconds
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.read_musicbrainz_job(p_visibility_seconds INTEGER)
RETURNS TABLE(msg_id BIGINT, message JSONB)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
    IF p_visibility_seconds < 1 OR p_visibility_seconds > 600 THEN
        RAISE EXCEPTION 'visibility timeout out of range' USING ERRCODE = '22023';
    END IF;
    RETURN QUERY
    SELECT queued.msg_id, queued.message
    FROM pgmq.read('melody_musicbrainz', p_visibility_seconds, 1) AS queued;
END;
$function$;

CREATE OR REPLACE FUNCTION public.archive_musicbrainz_message(p_message_id BIGINT)
RETURNS BOOLEAN
LANGUAGE SQL
SECURITY DEFINER
SET search_path = ''
AS $function$
    SELECT pgmq.archive('melody_musicbrainz', p_message_id);
$function$;

CREATE OR REPLACE FUNCTION public.delete_musicbrainz_message(p_message_id BIGINT)
RETURNS BOOLEAN
LANGUAGE SQL
SECURITY DEFINER
SET search_path = ''
AS $function$
    SELECT pgmq.delete('melody_musicbrainz', p_message_id);
$function$;

REVOKE ALL ON FUNCTION public.send_musicbrainz_job(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.send_musicbrainz_job_delayed(UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.read_musicbrainz_job(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.archive_musicbrainz_message(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.delete_musicbrainz_message(BIGINT) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.send_musicbrainz_job(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.send_musicbrainz_job_delayed(UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.read_musicbrainz_job(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.archive_musicbrainz_message(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.delete_musicbrainz_message(BIGINT) TO service_role;

-- The service_role invokes these through the melody_integration schema.
GRANT USAGE ON SCHEMA melody_integration TO service_role;
GRANT SELECT, INSERT, UPDATE ON
    melody_integration.musicbrainz_jobs,
    melody_integration.musicbrainz_cache
TO service_role;
GRANT EXECUTE ON FUNCTION melody_integration.acquire_rate_gate(UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION melody_integration.release_rate_gate(UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION melody_integration.release_rate_gate_after_failure(UUID, INTEGER) TO service_role;

COMMIT;
