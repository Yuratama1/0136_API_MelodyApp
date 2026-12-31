#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PG_BIN="${PG_BIN:-/opt/homebrew/opt/postgresql@17/bin}"
FOUNDATION_MIGRATION="$ROOT_DIR/supabase/migrations/20261230042617_melody_database_foundation.sql"
PROFILE_MIGRATION="$ROOT_DIR/supabase/migrations/20261230093907_melody_auth_profile_provisioning.sql"
PROFILE_UPDATE_MIGRATION="$ROOT_DIR/supabase/migrations/20261231023417_melody_profile_display_name_update_validation.sql"
TEST_SQL="$ROOT_DIR/supabase/tests/auth_profile_provisioning.sql"

for tool in initdb pg_ctl psql createdb postgres; do
  [[ -x "$PG_BIN/$tool" ]] || { echo "BLOCKED: missing executable $PG_BIN/$tool" >&2; exit 2; }
done
for file in "$FOUNDATION_MIGRATION" "$PROFILE_MIGRATION" "$PROFILE_UPDATE_MIGRATION" "$TEST_SQL"; do
  [[ -r "$file" ]] || { echo "BLOCKED: missing test input $file" >&2; exit 2; }
done

SERVER_VERSION="$("$PG_BIN/postgres" --version)"
EXPECTED_PG_MAJOR="${EXPECTED_PG_MAJOR:-17}"
[[ "$SERVER_VERSION" == *"$EXPECTED_PG_MAJOR."* ]] || {
  echo "BLOCKED: expected PostgreSQL major $EXPECTED_PG_MAJOR, found $SERVER_VERSION" >&2
  exit 2
}

TMP_BASE="${TMPDIR:-/private/tmp}"
TMP_ROOT="$(mktemp -d "${TMP_BASE%/}/melody-t15c-auth.XXXXXX")"
case "$TMP_ROOT" in
  /private/tmp/melody-t15c-auth.*|/var/folders/*/T/melody-t15c-auth.*) ;;
  *) echo "BLOCKED: unexpected temporary path: $TMP_ROOT" >&2; exit 2 ;;
esac
PGDATA="$TMP_ROOT/data"
SOCKET_DIR="$TMP_ROOT/socket"
LOG_FILE="$TMP_ROOT/postgres.log"
PORT=55441
mkdir -m 700 "$SOCKET_DIR"

cleanup() {
  if [[ -f "$PGDATA/postmaster.pid" ]]; then
    "$PG_BIN/pg_ctl" -D "$PGDATA" -m fast -w stop >/dev/null 2>&1 || true
  fi
  case "$TMP_ROOT" in
    /private/tmp/melody-t15c-auth.*|/var/folders/*/T/melody-t15c-auth.*) rm -rf "$TMP_ROOT" ;;
    *) echo "WARNING: left unexpected temporary directory in place: $TMP_ROOT" >&2 ;;
  esac
}
trap cleanup EXIT INT TERM

echo "PostgreSQL server: $SERVER_VERSION"
echo "Disposable cluster: $TMP_ROOT"
"$PG_BIN/initdb" -D "$PGDATA" --username="$(id -un)" --auth-local=trust --auth-host=scram-sha-256
"$PG_BIN/pg_ctl" -D "$PGDATA" -l "$LOG_FILE" \
  -o "-c listen_addresses='' -c unix_socket_directories='$SOCKET_DIR' -c port=$PORT" -w start

PSQL=("$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -h "$SOCKET_DIR" -p "$PORT" -U "$(id -un)")
CREATEDB=("$PG_BIN/createdb" -h "$SOCKET_DIR" -p "$PORT" -U "$(id -un)")
"${CREATEDB[@]}" melody_auth_test
"${PSQL[@]}" -d melody_auth_test -q <<'SQL'
CREATE SCHEMA auth;
CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  email_confirmed_at timestamptz
);
SQL

echo "Applying T-15B foundation migration to disposable test database..."
"${PSQL[@]}" -d melody_auth_test -q -f "$FOUNDATION_MIGRATION"
echo "Applying T-15C profile provisioning migration..."
"${PSQL[@]}" -d melody_auth_test -q -f "$PROFILE_MIGRATION"
echo "Applying T-15C display_name update validation migration..."
"${PSQL[@]}" -d melody_auth_test -q -f "$PROFILE_UPDATE_MIGRATION"
echo "Running Auth profile provisioning SQL tests..."
"${PSQL[@]}" -d melody_auth_test -f "$TEST_SQL"
echo "PASS: T-15C provisioning tests passed on disposable Auth-compatible PostgreSQL cluster"
