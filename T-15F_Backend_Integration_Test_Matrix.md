# T-15F — Backend Integration Test Matrix

Tests use fixtures, never Supabase Cloud credentials.

| Test group | Evidence | Environment |
|---|---|---|
| Health; missing/malformed token; signature/algorithm, issuer, audience, expiry, subject | `service/src/test/kotlin/melody/ApiTest.kt` | Ktor test host, generated RSA test keys |
| Invalid JSON/UUID; attempted user_id manipulation | ApiTest | Ktor test host, fake Recorder |
| Insert 201, retry 200, conflict 409, DB failure 503 | ApiTest | Mock Recorder; not database integration |
| JDBC insert/retry/conflict and authenticated HTTP retry | JdbcIntegrationTest | Actual disposable PostgreSQL, generated RSA JWT |
| Direct write denial; function owner RLS; session/null conflicts; new session; historical NULL | `supabase/tests/rls_privileges.sql` | Disposable PostgreSQL 17.12 |
| Concurrent identical/user conflict/song conflict; unsafe membership refusal | `scripts/test-rls-privileges.sh` | Two real database connections, isolated cluster |
| Foundation, FK/delete behavior, reconciliation, profile provisioning | Existing foundation/Auth harnesses | Disposable PostgreSQL 17.12 |

Run `RUN_KTOR_INTEGRATION=1 bash scripts/test-rls-privileges.sh` for the integrated database/API suite. This creates a disposable cluster with a private Unix socket and temporary loopback listener for JDBC, and cleans it afterwards. It never uses `melody_test`. A plain `./gradlew :service:test` skips the JDBC test when no disposable target is supplied.

Actual results and limitations are recorded in `docs/T-15_PACKAGE_1_IMPLEMENTATION_REPORT.md`. Live Supabase JWT keys, pooler login, email settings, and Android playback integration remain unverified. Storage and MusicBrainz are excluded.
