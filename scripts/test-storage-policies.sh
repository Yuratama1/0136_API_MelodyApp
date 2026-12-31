
#!/usr/bin/env bash
set -Eeuo pipefail
# Package 2 always creates its own disposable cluster. Never accept an arbitrary
# DATABASE_URL pointing at an Owner database. Original runner retained below.
exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/run-storage-disposable.sh"


PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_FILE="${PROJECT_ROOT}/supabase/tests/storage_policies.sql"

DATABASE_URL="${DATABASE_URL:-}"
PSQL_BIN="${PSQL_BIN:-psql}"

log_info() {
    printf '[INFO] %s\n' "$1"
}

log_success() {
    printf '[PASS] %s\n' "$1"
}

log_error() {
    printf '[ERROR] %s\n' "$1" >&2
}

fail() {
    log_error "$1"
    exit 1
}

log_info "Starting Melody T-15E Storage Policy Tests"

# 1. Validate input
[[ -n "$DATABASE_URL" ]] ||
    fail "DATABASE_URL is not set."

[[ -f "$TEST_FILE" ]] ||
    fail "Test SQL file not found: $TEST_FILE"

[[ -s "$TEST_FILE" ]] ||
    fail "Test SQL file is empty."

command -v "$PSQL_BIN" >/dev/null 2>&1 ||
    fail "psql executable not found: $PSQL_BIN"

log_success "Required input and test file verified."

# 2. Restrict execution to loopback database
if [[ ! "$DATABASE_URL" =~ ^postgres(ql)?://[^@]+@(localhost|127\.0\.0\.1|\[::1\]):[0-9]+/ ]]; then
    fail "Non-loopback or unsupported database URL. Remote execution blocked."
fi

log_success "Database URL uses a loopback host."

# 3. Verify database connection
log_info "Checking database connection..."

if ! "$PSQL_BIN" "$DATABASE_URL" \
    -X \
    -v ON_ERROR_STOP=1 \
    -Atc "SELECT current_database();" \
    >/dev/null
then
    fail "Database connection failed."
fi

DATABASE_NAME="$(
    "$PSQL_BIN" "$DATABASE_URL" \
        -X \
        -v ON_ERROR_STOP=1 \
        -Atc "SELECT current_database();"
)"

log_success "Connected to local database: $DATABASE_NAME"

# 4. Verify required Supabase objects
log_info "Checking required database objects..."

SCHEMA_STATUS="$(
    "$PSQL_BIN" "$DATABASE_URL" \
        -X \
        -v ON_ERROR_STOP=1 \
        -Atc "
            SELECT CASE
                WHEN to_regclass('storage.buckets') IS NOT NULL
                 AND to_regclass('storage.objects') IS NOT NULL
                 AND to_regclass('public.users') IS NOT NULL
                THEN 'READY'
                ELSE 'NOT_READY'
            END;
        "
)"

[[ "$SCHEMA_STATUS" == "READY" ]] ||
    fail "Required Supabase Storage or public.users schema is unavailable."

log_success "Required schemas are available."

# 5. Execute SQL tests
log_info "Executing Storage policy SQL tests..."

"$PSQL_BIN" "$DATABASE_URL" \
    -X \
    -v ON_ERROR_STOP=1 \
    -f "$TEST_FILE" ||
    fail "Storage policy SQL tests failed."

log_success "Storage policy SQL tests completed."

# 6. Summary
printf '\n'
printf '%s\n' "==========================================="
printf '%s\n' " MELODY T-15E STORAGE POLICY TEST SUMMARY"
printf '%s\n' "==========================================="
printf '%s\n' "Database : $DATABASE_NAME"
printf '%s\n' "Test     : storage_policies.sql"
printf '%s\n' "Status   : PASS"
printf '%s\n' "==========================================="
printf '\n'

exit 0
