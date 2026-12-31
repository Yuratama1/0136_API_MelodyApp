-- Package 1: refuse unsafe existing roles; do not take over unknown roles.
BEGIN;
DO $$
DECLARE r record;
BEGIN
    IF (SELECT count(*) FROM pg_roles WHERE rolname IN ('melody_play_history_owner','melody_ktor_login')) <> 2 THEN
        RAISE EXCEPTION 'Required trusted recording roles are missing';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_index i JOIN pg_class idx ON idx.oid=i.indexrelid
        WHERE idx.oid=to_regclass('public.play_history_session_id_unique')
          AND i.indrelid='public.play_history'::regclass AND i.indisunique
          AND i.indisvalid AND i.indisready AND i.indimmediate
          AND i.indnkeyatts=1 AND i.indnatts=1 AND i.indexprs IS NULL
          AND i.indkey::text=(SELECT attnum::text FROM pg_attribute WHERE attrelid=i.indrelid AND attname='session_id')
          AND pg_get_expr(i.indpred,i.indrelid)='(session_id IS NOT NULL)'
    ) THEN
        RAISE EXCEPTION 'Global session uniqueness index definition mismatch';
    END IF;
    FOR r IN SELECT * FROM pg_roles WHERE rolname IN ('melody_play_history_owner','melody_ktor_login') LOOP
        IF (r.rolname='melody_ktor_login' AND NOT r.rolcanlogin) THEN
            RAISE EXCEPTION 'Ktor recording role must have LOGIN';
        END IF;
        IF r.rolsuper OR r.rolbypassrls OR r.rolcreaterole OR r.rolcreatedb OR r.rolreplication
           OR r.rolinherit OR (r.rolname='melody_play_history_owner' AND r.rolcanlogin) THEN
            -- Prior migration creates roles with default INHERIT. With no memberships,
            -- disabling inheritance does not take away any effective inherited grant.
            IF r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole
               AND NOT r.rolcreatedb AND NOT r.rolreplication
               AND NOT (r.rolname='melody_play_history_owner' AND r.rolcanlogin)
               AND NOT EXISTS (SELECT 1 FROM pg_auth_members WHERE roleid=r.oid OR member=r.oid) THEN
                EXECUTE format('ALTER ROLE %I NOINHERIT', r.rolname);
            ELSE
                RAISE EXCEPTION 'Unsafe trusted recording role attributes: %', r.rolname;
            END IF;
        END IF;
        IF EXISTS (SELECT 1 FROM pg_auth_members WHERE roleid=r.oid OR member=r.oid) THEN
            RAISE EXCEPTION 'Unauthorized trusted recording role membership: %', r.rolname;
        END IF;
        IF has_schema_privilege(r.rolname,'public','CREATE') OR has_schema_privilege(r.rolname,'auth','CREATE') THEN
            RAISE EXCEPTION 'Excessive trusted recording schema privileges: %', r.rolname;
        END IF;
        IF EXISTS (SELECT 1 FROM pg_class c WHERE c.relnamespace='public'::regnamespace
                   AND c.relkind IN ('r','p') AND c.oid <> 'public.play_history'::regclass
                   AND (has_table_privilege(r.rolname,c.oid,'SELECT,INSERT,UPDATE,DELETE')
                        OR has_any_column_privilege(r.rolname,c.oid,'SELECT,INSERT,UPDATE'))) THEN
            RAISE EXCEPTION 'Unexpected application table grants: %', r.rolname;
        END IF;
        IF EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='public'::regnamespace AND relowner=r.oid) THEN
            RAISE EXCEPTION 'Trusted recording role must not own application tables: %', r.rolname;
        END IF;
        IF has_table_privilege(r.rolname,'public.play_history','UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_any_column_privilege(r.rolname,'public.play_history','UPDATE,REFERENCES') THEN
            RAISE EXCEPTION 'Excessive trusted recording table privileges: %', r.rolname;
        END IF;
        IF r.rolname='melody_ktor_login' AND
           (has_table_privilege(r.rolname,'public.play_history','SELECT,INSERT') OR
            has_any_column_privilege(r.rolname,'public.play_history','SELECT,INSERT,UPDATE')) THEN
            RAISE EXCEPTION 'Ktor role must not have direct table or column access';
        END IF;
    END LOOP;
END $$;

CREATE FUNCTION melody_private.record_play_history_result(p_user_id uuid, p_song_id uuid, p_session_id uuid)
RETURNS TABLE(id uuid, user_id uuid, song_id uuid, session_id uuid, played_at timestamptz, created boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE existing_id uuid; result public.play_history;
BEGIN
    IF p_user_id IS NULL OR p_song_id IS NULL OR p_session_id IS NULL THEN
        RAISE EXCEPTION 'Recording parameters must not be null' USING ERRCODE='22004';
    END IF;
    -- Serialize this session before the lookup, so created/retry is exact even
    -- across concurrent requests. Hash collisions only serialize unrelated sessions.
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_session_id::text,0));
    PERFORM pg_catalog.set_config('melody.play_history_session_id',p_session_id::text,true);
    SELECT h.id INTO existing_id FROM public.play_history h WHERE h.session_id=p_session_id;
    result := melody_private.record_play_history(p_user_id,p_song_id,p_session_id);
    RETURN QUERY SELECT result.id,result.user_id,result.song_id,result.session_id,result.played_at,existing_id IS NULL;
END $$;
ALTER FUNCTION melody_private.record_play_history_result(uuid,uuid,uuid) OWNER TO melody_play_history_owner;
REVOKE ALL ON FUNCTION melody_private.record_play_history_result(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION melody_private.record_play_history_result(uuid,uuid,uuid) TO melody_ktor_login;
COMMIT;
