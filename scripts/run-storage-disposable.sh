#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PG_BIN="${PG_BIN:-/opt/homebrew/opt/postgresql@17/bin}"
[[ "$("$PG_BIN/postgres" --version)" == *"17."* ]] || { echo 'BLOCKED: PostgreSQL 17 required'; exit 2; }
TEST_ROOT="$(mktemp -d "${TMPDIR:-/private/tmp}/melody-p2-storage.XXXXXX")"
PGDATA="$TEST_ROOT/data"
mkdir -m 700 "$TEST_ROOT/socket"
LISTEN=""
if [[ "${RUN_STORAGE_INTEGRATION:-0}" == "1" ]]; then LISTEN="127.0.0.1"; fi
cleanup() {
 if [[ -f "$PGDATA/postmaster.pid" ]]; then "$PG_BIN/pg_ctl" -D "$PGDATA" -m fast -w stop >/dev/null 2>&1 || true; fi
 case "$TEST_ROOT" in /private/tmp/melody-p2-storage.*|/var/folders/*/T/melody-p2-storage.*) rm -rf "$TEST_ROOT";; esac
}
trap cleanup EXIT
"$PG_BIN/initdb" -D "$PGDATA" --auth-local=trust --auth-host=scram-sha-256 >/dev/null
"$PG_BIN/pg_ctl" -D "$PGDATA" -l "$TEST_ROOT/server.log" -o "-c listen_addresses='$LISTEN' -c unix_socket_directories='$TEST_ROOT/socket' -c port=55447" -w start >/dev/null
PSQL=("$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -h "$TEST_ROOT/socket" -p 55447 -d postgres)
"${PSQL[@]}" -q <<'SQL'
CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY,raw_user_meta_data jsonb NOT NULL DEFAULT '{}',email_confirmed_at timestamptz);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
CREATE SCHEMA storage;
-- Compatibility fixture for the documented operation helper, not a managed
-- Supabase Storage server. Its real installation is a deployment prerequisite.
CREATE FUNCTION storage.allow_any_operation(text[]) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT coalesce(current_setting('fixture.storage_operation',true)=ANY($1),false) $$;
CREATE TABLE storage.buckets(id text PRIMARY KEY,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),bucket_id text REFERENCES storage.buckets(id),name text);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA storage TO anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON storage.objects TO anon,authenticated;
SQL
for f in 20261230042617_melody_database_foundation.sql 20261230093907_melody_auth_profile_provisioning.sql 20261230103342_melody_storage_setup.sql 20261230120000_melody_rls_privileges.sql 20261230190000_melody_play_history_trusted_recording.sql 20261231023417_melody_profile_display_name_update_validation.sql 20261231025436_melody_trusted_recording_hardening.sql 20261231030728_melody_storage_trusted_path.sql 20261231150000_admin_create.sql; do
 if [[ "$f" == "20261231030728_melody_storage_trusted_path.sql" ]]; then
  "${PSQL[@]}" -q -c "UPDATE storage.buckets SET file_size_limit=1 WHERE id='catalog-audio'"
  if "${PSQL[@]}" -q -f "$ROOT/supabase/migrations/$f" >"$TEST_ROOT/bucket-mismatch.log" 2>&1; then echo 'FAIL: bucket mismatch accepted'; exit 1; fi
  grep -q 'Existing bucket configuration mismatch' "$TEST_ROOT/bucket-mismatch.log"
  [[ "$("${PSQL[@]}" -Atc "SELECT file_size_limit FROM storage.buckets WHERE id='catalog-audio'")" == "1" ]]
  "${PSQL[@]}" -q -c "UPDATE storage.buckets SET file_size_limit=52428800 WHERE id='catalog-audio'; CREATE POLICY melody_p2_collision ON storage.objects FOR SELECT TO authenticated USING(false);"
  if "${PSQL[@]}" -q -f "$ROOT/supabase/migrations/$f" >"$TEST_ROOT/policy-mismatch.log" 2>&1; then echo 'FAIL: policy collision accepted'; exit 1; fi
  grep -q 'policy name collision' "$TEST_ROOT/policy-mismatch.log"
  "${PSQL[@]}" -q -c "DROP POLICY melody_p2_collision ON storage.objects;"
  echo 'PASS: existing bucket mismatch and policy collision refused without replacement'
 fi
 "${PSQL[@]}" -q -f "$ROOT/supabase/migrations/$f" >/dev/null
done
"${PSQL[@]}" -f "$ROOT/supabase/tests/storage_policies.sql"
# Existing bucket mismatch and policy/role collisions must refuse, never replace.
if "${PSQL[@]}" -f "$ROOT/supabase/migrations/20261231030728_melody_storage_trusted_path.sql" >"$TEST_ROOT/collision.log" 2>&1; then echo 'FAIL: role collision accepted'; exit 1; fi
grep -q 'already exists' "$TEST_ROOT/collision.log"
echo 'PASS: Storage migration collision rejected without replacement'
echo 'PASS: disposable Storage metadata/RLS tests (not actual Supabase Storage API)'

if [[ "${RUN_STORAGE_INTEGRATION:-0}" == "1" ]]; then
 "${PSQL[@]}" -q <<'SQL'
INSERT INTO auth.users(id,raw_user_meta_data) VALUES ('bc000000-0000-0000-0000-000000000001','{"display_name":"Storage Admin"}'),('bc000000-0000-0000-0000-000000000002','{"display_name":"Storage User"}');
UPDATE public.users SET role='admin' WHERE id='bc000000-0000-0000-0000-000000000001';
INSERT INTO public.artists(id,name) VALUES ('bc200000-0000-0000-0000-000000000001','Storage Artist Fixture');
INSERT INTO public.albums(id,title,artist_id) VALUES ('bc100000-0000-0000-0000-000000000001','Storage Album Fixture','bc200000-0000-0000-0000-000000000001');
SQL
 sed -i '' '1i\
host all melody_storage_login 127.0.0.1/32 trust
' "$PGDATA/pg_hba.conf"
 "$PG_BIN/pg_ctl" -D "$PGDATA" reload >/dev/null
 MELODY_STORAGE_TEST_DB_URL="jdbc:postgresql://127.0.0.1:55447/postgres" "$ROOT/gradlew" -p "$ROOT" :service:test :service:build --rerun-tasks --no-daemon
fi
