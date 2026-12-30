
#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PG_BIN="${PG_BIN:-/opt/homebrew/opt/postgresql@17/bin}"

MIGRATION_T15B="$ROOT_DIR/supabase/migrations/20261230042617_melody_database_foundation.sql"
MIGRATION_T15C="$ROOT_DIR/supabase/migrations/20261230093907_melody_auth_profile_provisioning.sql"
MIGRATION_T15D_RLS="$ROOT_DIR/supabase/migrations/20261230120000_melody_rls_privileges.sql"
MIGRATION_T15D_TRUSTED="$ROOT_DIR/supabase/migrations/20261230190000_melody_play_history_trusted_recording.sql"

TEST_SQL="$ROOT_DIR/supabase/tests/rls_privileges.sql"

# =========================================================
# 1. Validate required executables
# =========================================================

for tool in initdb pg_ctl psql createdb postgres; do
    if [[ ! -x "$PG_BIN/$tool" ]]; then
        echo "BLOCKED: missing executable $PG_BIN/$tool" >&2
        exit 2
    fi
done

# =========================================================
# 2. Validate required files
# =========================================================

for file in \
    "$MIGRATION_T15B" \
    "$MIGRATION_T15C" \
    "$MIGRATION_T15D_RLS" \
    "$MIGRATION_T15D_TRUSTED" \
    "$TEST_SQL"; do

    if [[ ! -r "$file" ]]; then
        echo "BLOCKED: missing test input $file" >&2
        exit 2
    fi

    if [[ ! -s "$file" ]]; then
        echo "BLOCKED: empty test input $file" >&2
        exit 2
    fi
done

# =========================================================
# 3. Validate PostgreSQL version
# =========================================================

SERVER_VERSION="$("$PG_BIN/postgres" --version)"

EXPECTED_PG_MAJOR="${EXPECTED_PG_MAJOR:-17}"

if [[ "$SERVER_VERSION" != *"$EXPECTED_PG_MAJOR."* ]]; then
    echo "BLOCKED: expected PostgreSQL major $EXPECTED_PG_MAJOR, found $SERVER_VERSION" >&2
    exit 2
fi

# =========================================================
# 4. Create disposable PostgreSQL cluster
# =========================================================

TMP_BASE="${TMPDIR:-/private/tmp}"

TMP_ROOT="$(mktemp -d "${TMP_BASE%/}/melody-t15d-rls.XXXXXX")"

case "$TMP_ROOT" in
    /private/tmp/melody-t15d-rls.*|/var/folders/*/T/melody-t15d-rls.*)
        ;;
    *)
        echo "BLOCKED: unexpected temporary path: $TMP_ROOT" >&2
        exit 2
        ;;
esac

PGDATA="$TMP_ROOT/data"
SOCKET_DIR="$TMP_ROOT/socket"
LOG_FILE="$TMP_ROOT/postgres.log"

PORT=55443

mkdir -m 700 "$SOCKET_DIR"

# =========================================================
# 5. Cleanup handler
# =========================================================

cleanup() {
    if [[ -f "$PGDATA/postmaster.pid" ]]; then
        "$PG_BIN/pg_ctl" \
            -D "$PGDATA" \
            -m fast \
            -w stop >/dev/null 2>&1 || true
    fi

    case "$TMP_ROOT" in
        /private/tmp/melody-t15d-rls.*|/var/folders/*/T/melody-t15d-rls.*)
            rm -rf "$TMP_ROOT"
            ;;
        *)
            echo "WARNING: left unexpected temporary directory in place: $TMP_ROOT" >&2
            ;;
    esac
}

trap cleanup EXIT INT TERM

# =========================================================
# 6. Initialize PostgreSQL
# =========================================================

echo "PostgreSQL server: $SERVER_VERSION"
echo "Disposable cluster: $TMP_ROOT"

"$PG_BIN/initdb" \
    -D "$PGDATA" \
    --username="$(id -un)" \
    --auth-local=trust \
    --auth-host=scram-sha-256

"$PG_BIN/pg_ctl" \
    -D "$PGDATA" \
    -l "$LOG_FILE" \
    -o "-c listen_addresses='' -c unix_socket_directories='$SOCKET_DIR' -c port=$PORT" \
    -w start

PSQL=(
    "$PG_BIN/psql"
    -X
    -v ON_ERROR_STOP=1
    -h "$SOCKET_DIR"
    -p "$PORT"
    -U "$(id -un)"
)

CREATEDB=(
    "$PG_BIN/createdb"
    -h "$SOCKET_DIR"
    -p "$PORT"
    -U "$(id -un)"
)

# =========================================================
# 7. Create disposable test database
# =========================================================

"${CREATEDB[@]}" melody_rls_test

"${PSQL[@]}" -d melody_rls_test -q <<'SQL'

CREATE ROLE anon NOLOGIN;

CREATE ROLE authenticated NOLOGIN;

CREATE SCHEMA auth;

CREATE TABLE auth.users (
    id uuid PRIMARY KEY,
    raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb,
    email_confirmed_at timestamptz
);

CREATE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $$
    SELECT nullif(
        current_setting('request.jwt.claim.sub', true),
        ''
    )::uuid
$$;

GRANT USAGE ON SCHEMA auth TO authenticated;

GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;

SQL

# =========================================================
# 8. Apply migrations in order
# =========================================================

echo ""
echo "=============================================="
echo "Applying Melody migrations"
echo "=============================================="

echo "[1/4] Applying T-15B database foundation..."

"${PSQL[@]}" \
    -d melody_rls_test \
    -q \
    -f "$MIGRATION_T15B"

echo "[2/4] Applying T-15C auth profile provisioning..."

"${PSQL[@]}" \
    -d melody_rls_test \
    -q \
    -f "$MIGRATION_T15C"

echo "[3/4] Applying T-15D RLS privileges..."

"${PSQL[@]}" \
    -d melody_rls_test \
    -q \
    -f "$MIGRATION_T15D_RLS"

echo "[4/4] Applying T-15D trusted recording..."

"${PSQL[@]}" \
    -d melody_rls_test \
    -q \
    -f "$MIGRATION_T15D_TRUSTED"

echo ""
echo "All required migrations applied."

# =========================================================
# 9. Execute RLS and privilege tests
# =========================================================

echo ""
echo "=============================================="
echo "Running RLS and privilege tests"
echo "=============================================="

"${PSQL[@]}" \
    -d melody_rls_test \
    -f "$TEST_SQL"

# =========================================================
# 10. Final result
# =========================================================

echo ""
echo "=============================================="
echo "PASS: T-15D RLS and trusted recording tests"
echo "passed on disposable PostgreSQL cluster."
echo "=============================================="

echo "No Supabase Cloud database was accessed."
echo "Temporary PostgreSQL cluster will be removed."
