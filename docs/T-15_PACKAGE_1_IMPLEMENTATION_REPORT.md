# T-15 Backend Completion Package 1 — Implementation Evidence

Status: **IMPLEMENTED AND VERIFIED locally**, with integration limitations below. Backend overall remains **PARTIAL**; Storage and MusicBrainz are excluded.

## Repository and authorization

Repository `0136_API_MelodyApp`, branch `feature/melody-full-implementation`. Initial HEAD `25e78d5`; implementation commit `b417074`. Current Package 1 task explicitly approves local Ktor/trusted recording implementation and testing, superseding the prior pending-service blocker. Historical design documents retain their original approval labels. SRS v0.1 was not found in the checkout; explicit task requirements and accepted baseline documents were used. Neither SRS nor Android was changed.

Inspected T-11B/T-11E local baselines, T-15A, T-15D-R1/R2, prior implementation report, current migrations and test runners. Existing untracked documentation, backups, Storage/MusicBrainz artifacts were preserved and excluded from the implementation commit.

## Implemented features and changes

- Native Java 21 / Kotlin Gradle Ktor service in `service/`, with reusable Gradle wrapper copied from the Android repository (Android read-only).
- `GET /health` liveness, `POST /api/v1/play-history` trusted recording.
- JWT cryptographic signature verification with an explicitly configured RS256 or ES256 public key, issuer/audience checks, required expiry and strict UUID subject. No decode-only authorization, no JWT or credential logging.
- Strict request schema: song/session UUID only; client `user_id` is rejected. User identity always comes from verified subject.
- Parameterized JDBC call as `melody_ktor_login`. No direct table writes, no service-role key, and generic API errors without database details.
- New hardening migration preserves historical migrations. It rejects unsafe role attributes/memberships, table ownership and unexpected application-table/column privileges, checks the global unique session index, and disables default inheritance only when roles are otherwise safe and have no memberships. It does not reset passwords or take over unknown privileged roles.
- A private result wrapper uses a transaction advisory lock per session to distinguish a new insert (`created=true`) from a retry (`false`) under concurrency. The underlying function keeps approved FK, RLS and conflict behavior. Hash collisions merely serialize unrelated sessions.
- Expanded SQL/shell regression tests for nulls, song conflict, new sessions, historical NULL sessions, role membership collision, and concurrent identical/user-conflicting/song-conflicting calls.
- T-15F contract and test matrix filled with implemented behavior and explicit limitations.

Changed paths: `.gitignore`, `gradlew`, `gradle/wrapper/*`, `settings.gradle.kts`, `service/build.gradle.kts`, `service/src/main/kotlin/melody/Main.kt`, `service/src/test/kotlin/melody/ApiTest.kt`, `scripts/test-rls-privileges.sh`, `supabase/tests/rls_privileges.sql`, `supabase/migrations/20261231025436_melody_trusted_recording_hardening.sql`, both T-15F documents, and this report.

## Actual tests

Executed on disposable PostgreSQL 17.12, private temp data/socket directories. For JDBC tests only, the disposable cluster listens on loopback port 55443 with a temporary test-only login rule. Existing clusters/services, `melody_test`, and Supabase Cloud are not used. Cleanup stops and removes only the generated disposable cluster.

| Command / group | Actual outcome |
|---|---|
| `bash scripts/test-database-foundation.sh` | PASS: fresh foundation, keys/checks/indexes, FK/delete behavior, idempotency, empty legacy reconciliation, populated legacy refusal |
| `bash scripts/test-auth-profile-provisioning.sh` | PASS: provisioning, role forcing, Unicode/trim/control/boundaries, update validation and rollback |
| `RUN_KTOR_INTEGRATION=1 bash scripts/test-rls-privileges.sh` | PASS: RLS, function-owner security, session cases, membership refusal, concurrent cases, Ktor/JDBC build/test |
| Ktor ApiTest | 17 tests, 0 failures/errors/skips, generated RSA fixture keys and mock Recorder |
| JdbcIntegrationTest | 1 test, 0 failures/errors/skips; real JDBC insert/retry/conflict plus HTTP JWT request through Ktor to PostgreSQL |
| `:service:build` | BUILD SUCCESSFUL, distributions produced locally |
| `bash -n scripts/*.sh` | PASS |
| `git diff --check` and staged diff check | PASS |

Exact final output excerpts:

```text
PASS: concurrent trusted Play History requests returned one idempotent row.
PASS: unauthorized function-owner membership rejects migration.
PASS: concurrent conflicting user rejected with SQLSTATE P0001.
PASS: concurrent conflicting song rejected with SQLSTATE P0001.
BUILD SUCCESSFUL in 10s
PASS: T-15D RLS and trusted recording tests
passed on disposable PostgreSQL cluster.
```

HTTP fixture cases cover missing/malformed token, wrong signature/algorithm, expired/missing expiry, wrong issuer/audience/subject, malformed JSON, invalid UUID, identity manipulation, successful creation, retry, conflict and database failure. Mock database-failure coverage does not prove real network-outage handling. JDBC integration uses a genuine restricted login role and generated JWT keys; it is not live Supabase JWT integration.

No final test failures. The first sandboxed Gradle invocation was blocked by cache lock permissions; authorized execution outside that restriction succeeded. Negative foundation cases intentionally emit ERROR/REFUSAL output; they are expected tests and preserve conflicting schema/data.

## Migration allowlist and safety

Harness explicitly applies only:

1. `20261230042617_melody_database_foundation.sql`
2. `20261230093907_melody_auth_profile_provisioning.sql`
3. `20261230120000_melody_rls_privileges.sql`
4. `20261230190000_melody_play_history_trusted_recording.sql`
5. `20261231023417_melody_profile_display_name_update_validation.sql`
6. `20261231025436_melody_trusted_recording_hardening.sql`

The final integrated test applied these in chronological order. Storage and MusicBrainz files are excluded. Do not blindly run a remote apply of every file in `supabase/migrations`. A future remote task must inspect existing role ownership/grants before applying historical migrations; passing local fixtures does not attest managed Supabase privileges. The new hardening migration raises errors transactionally rather than resetting privileged existing roles. It is a versioned migration, not a replayable configuration script.

## API and local run

See `T-15F_Backend_Integration_Contract.md` for payloads, status codes and environment configuration. Native run:

```sh
./gradlew :service:run
```

Supply `JWT_ALGORITHM=ES256`, `JWT_JWKS_URL` (HTTPS JWKS endpoint), `JWT_KEY_ID` (exact active key `kid`), `JWT_ISSUER`, `JWT_AUDIENCE`, `DB_URL`, `DB_USERNAME=melody_ktor_login`, `DB_PASSWORD`; optional `PORT` defaults to 8080. Do not put real credentials in Git, command arguments, shell history, or logs. JDBC SSL settings must match the separately authorized target. The server binds loopback. The Owner must verify the actual Supabase signing algorithm/key and database connectivity before live use. No keys or credentials were requested or stored by this task.

Health returns 200. Recording returns 201 new / 200 identical retry / 409 session conflict / 400 invalid input / 401 invalid auth / 503 service/database failure. Database generates ID/time. Android remains responsible for D-13 actual listening threshold and one session ID per playback session; this package does not implement Android playback.

## Remaining limits and blockers

- **IMPLEMENTED BUT NOT VERIFIED live:** Supabase signing configuration, pooler access for restricted custom role, role provisioning under managed Supabase privileges, actual JWT key rotation. Public-key rotation currently requires config update/restart. HS256 is not supported; no assumption is made about the Cloud algorithm.
- **PARTIAL:** End-to-end Android playback/threshold recording is outside the backend package. The service verifies identity but cannot prove listening duration.
- **BLOCKED / excluded next package:** Storage physical names, byte interpretation, trusted content validation, signed URL lifecycle and other existing T-12H decisions; no Storage migration executed.
- **NOT IMPLEMENTED / excluded:** MusicBrainz activation, deployment and remote migration.
- PostgreSQL 18.7 was not tested in this run. No performance load target or production recovery result is claimed.
- Restricted role collision checks were executed for unauthorized membership; every possible catalog privilege collision was not individually fault-injected. Actual managed-project grants require a separately approved preflight.

## Git / review

Implementation: `b417074` (`feat: implement native Ktor trusted recording with role hardening`). Documentation is committed separately after this report. No push, merge or deployment. Existing untracked local artifacts remain untouched and unstaged. PM should review the local source, SQL/RLS boundaries, test evidence, and configuration contract before authorizing any next environment.

Official references: [Ktor JWT](https://ktor.io/docs/server-jwt.html), [Ktor tests](https://ktor.io/docs/server-testing.html). Authentication fixtures validate signature/claim behavior locally; they do not attest the Cloud identity provider.
