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

## Package 2 executed verification addendum

This section records actual evidence and supersedes older Storage test plans/status claims above.

| Coverage | Evidence / environment |
|---|---|
| MIME, extension, full decode, corruption, size and unsafe filename checks | StorageTest: generated images, silent PCM WAV, synthetic silent MP3 frames and fixed 1-pixel WebP fixture; no real music |
| Upload/replacement/orphans/error recovery and signed refresh | StorageLifecycleTest with fake catalog/Storage transport |
| JWT-protected upload/refresh endpoints and public artwork URL | StorageHttpTest, Ktor test host with RSA fixture keys |
| Real standard/TUS HTTP requests, 6 MiB chunks, HEAD resume, signing payload, recursive listing | StorageTransportTest and StorageStandardTransportTest, loopback HTTP mock; not Supabase Storage |
| Reference update, normal-user denial, stale CAS and concurrent CAS | StorageJdbcTest, real restricted database role on disposable PostgreSQL 17.12 |
| Buckets, anon denial, authenticated download, direct signing/write bypass denial, role isolation, bucket/policy/role collision refusal | storage_policies.sql and disposable harness; managed schema and operation helper are explicit compatibility fixtures |
| Foundation/Auth/Play History and existing HTTP/JWT behavior | Existing harnesses rerun; Owner's pending RLS test edits preserved |

Run `RUN_STORAGE_INTEGRATION=1 bash scripts/test-storage-policies.sh` for Storage SQL, mock HTTP, decoder and JDBC tests. This always creates a disposable cluster; caller-supplied DATABASE_URL cannot redirect it to an existing DB. A separate `RUN_KTOR_INTEGRATION=1 bash scripts/test-rls-privileges.sh` runs Play History JDBC tests. Each respective JDBC test is skipped when its fixture URL is absent. Actual totals, failures repaired, and limits are in `docs/T-15_PACKAGE_2_IMPLEMENTATION_REPORT.md`.

Cloud tests (public image delivery/CDN, real TUS, live signed URL expiry, actual managed-helper dispatch and server credential) remain NOT VERIFIED. Android integration, upload avatar, physical deletion and automatic orphan cleanup are not implemented in this package.
