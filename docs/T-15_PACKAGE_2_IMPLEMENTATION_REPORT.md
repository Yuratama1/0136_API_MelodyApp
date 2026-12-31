# T-15 Backend Completion Package 2 — Storage Evidence

**Status: IMPLEMENTED AND VERIFIED locally; live Supabase Storage NOT VERIFIED. Backend overall PARTIAL.**

## Repository and preserved work

Repository `0136_API_MelodyApp`, existing branch `feature/melody-full-implementation`, initial HEAD `ca81214`. Reviewed current T-11B/T-11E, T-12H, T-15A, Package 1 report, migrations, service and tests. Locked SRS v0.1 was not found in the checkout; explicit Package 2 decisions and accepted baseline documents were used. No SRS or Android edits.

The Owner had pending tracked edits to T-15F contract/matrix and `supabase/tests/rls_privileges.sql`, plus untracked baseline/Storage/MusicBrainz artifacts. The RLS file was not modified or staged by this task. The contract/matrix received scoped appendices; their prior pending edits are preserved unstaged by staging only the new appendices against HEAD. The pre-existing Storage migration was adopted unchanged together with a new hardening migration; its legacy direct-Admin write policies must never be used without the final restrictive migration.

## Implemented features / technical decisions

H-01–H-12 local resolutions are recorded in `T-15_PACKAGE_2_STORAGE_DECISION_AMENDMENT.md` without editing SRS/T-11B/T-11E/T-12H. Three buckets only, matching approved public/private flags, MIME lists and MiB limits. Playlist covers stay local; no avatar bucket or MusicBrainz activation.

The Ktor service now provides:

| Endpoint | Access / implemented behavior |
|---|---|
| POST `/api/v1/catalog-files/{kind}/{id}` | Verified JWT + current database Admin; bounded raw binary upload, content validation, unique version path, then CAS reference update |
| POST `/api/v1/songs/{id}/audio-url` | Reverify JWT/current user each call; request signed URL for 1800 seconds; no-store response |
| GET `/api/v1/catalog-files/{kind}/{id}/public-url` | Public image URL for artwork/artist only |
| GET `/api/v1/storage/orphan-candidates/{kind}` | Admin-only paginated recursive inventory minus current references; no deletion |

Existing health and Play History endpoints remain. Supabase PostgREST remains the primary catalog/library backend. Request/response/error details and environment settings are in the T-15F Package 2 appendices.

Uploads never use the original filename as a path. MIME, basename/extension, file size, framing/signature and actual content are checked. PNG CRC/chunk integrity plus full decode, JPEG full decode with warning rejection, static WebP full decode, full MP3 frame decoding through JLayer, and bounded PCM/IEEE-float WAV structural/sample validation are implemented. Empty/truncated/corrupt/mismatched/unsupported files are rejected. Animated images, non-PCM/non-float WAV, free-bitrate MP3 and some exotic tag variants are deliberately rejected rather than accepted without validation. Decoder support is not a universal media repair capability.

Maxima: MP3 20 MiB, WAV 50 MiB, artwork/artist 5 MiB. Audio above 6,000,000 bytes uses TUS, conservatively covering the old 6 MB wording; chunk size is 6 MiB except the final chunk. TUS offset recovery uses HEAD with bounded retries. No active object is overwritten. Two concurrent validations per process, 64 KiB streaming buffers, private bounded temporary files, and a 16-million-pixel image cap bound memory/disk use per active operation. A whole bounded media file is read for decoding; this is not zero-copy streaming. Journals accumulate until operator-managed retention; monitor available disk. Process crash can leave a private temporary file, which requires operator inspection.

## Database security

New `20261231030728_melody_storage_trusted_path.sql`:

- checks managed Storage tables, RLS and operation-aware helper presence;
- rejects role/policy collisions and incompatible bucket configuration without replacement;
- inserts only absent buckets;
- adds restrictive app-role INSERT/UPDATE/DELETE gates so legacy permissive Admin policies cannot bypass server validation;
- allows authenticated audio downloads/info while denying client signing/listing on audio through an operation-aware restrictive SELECT gate;
- creates separate `melody_storage_login` with no privileged attributes/inheritance/memberships, only catalog reference-column writes and `users.id/role` lookup;
- leaves `melody_ktor_login` and Play History privileges unchanged.

Ktor queries the database for Admin status; it never trusts request role/metadata. Reference update is a parameterized SQL transaction with an expected-path condition. Stale/concurrent replacement yields 409; tests show only one concurrent update wins. No signed URL is persisted to a database row.

Storage HTTP transport uses a distinct server-side legacy service-role JWT. It bypasses Storage RLS, so it is kept only in server environment and used after authorization/content validation. This key is broad privilege, not a per-bucket key; compromise of the service environment remains a significant operational risk. It is never given to Android. Play History continues using its own restricted JDBC identity. Live managed-role grants and actual gateway credential compatibility have not been verified.

## Failure recovery and deletion boundary

Private operation journal states record object path/catalog ID only, without credentials or signed URL. Journal precedes upload. Upload failure does not update DB. DB failure/CAS conflict retains the uploaded object and an uncertainty record. Commit-outcome uncertainty must be resolved by checking the current DB before cleanup. This is not a distributed transaction, automatic reconciliation worker, durable TUS restart worker, or power-loss-proof journal. TUS resumes within a request; after process failure the operator inspects uncertain operations and orphan candidates.

Replacement keeps the old object. Orphan candidates are advisory snapshots that can race with concurrent changes. This package implements no physical deletion endpoint and no automatic cleanup; it never deletes an active or unreferenced user object. Only its own generated temporary test/upload files are removed.

## Actual tests

| Command / test group | Actual result / scope |
|---|---|
| `bash scripts/test-database-foundation.sh` | PASS: foundation, checks/keys/indexes/FKs/delete behavior, idempotency and legacy refusal/reconciliation |
| `bash scripts/test-auth-profile-provisioning.sh` | PASS: signup/profile validation and rollback |
| `RUN_KTOR_INTEGRATION=1 bash scripts/test-rls-privileges.sh` | PASS: existing Owner-edited RLS suite, trusted recording concurrency, HTTP/JWT and real Play History JDBC; BUILD SUCCESSFUL |
| `RUN_STORAGE_INTEGRATION=1 bash scripts/test-storage-policies.sh` | PASS: disposable SQL policies and real restricted-role Storage JDBC, all media/lifecycle/HTTP mock tests; BUILD SUCCESSFUL in 20s |
| `bash scripts/test-storage-policies.sh` after collision additions | PASS: bucket mismatch, policy collision, role collision and behavioral gates |
| `bash -n scripts/*.sh` | PASS |
| `git diff --check`, staged whitespace check | PASS |

Final Storage-run JUnit XML: 45 tests total, 44 executed, 0 failures, 0 errors, 1 skipped. The skipped test is Play History JDBC because that run supplies only the Storage disposable URL. The separate Package 1 regression run executed Play History JDBC successfully. Storage-related cases: 16 media validation, 7 lifecycle, 1 HTTP routes, 1 TUS HTTP transport, 1 standard transport/listing, 1 JDBC test (including concurrent CAS). Existing JWT/API fixture tests: 17. Database integration tests skip explicitly when their specific disposable fixture environment is absent.

Exact SQL output includes:

```text
PASS: existing bucket mismatch and policy collision refused without replacement
PASS: direct client signing denied; Ktor controls expiry
PASS: restrictive gates block Admin direct mutation despite permissive legacy policies
PASS: Play History role unchanged
PASS: Storage role cannot read personal names or escalate role
PASS: Storage migration collision rejected without replacement
PASS: disposable Storage metadata/RLS tests (not actual Supabase Storage API)
```

Decoder fixtures are generated images, silent PCM WAV, silent synthetic MP3 frames, and a trivial fixed one-pixel WebP; no real music or copyrighted assets were uploaded or fetched. HTTP Storage tests use an in-process loopback mock, including standard no-upsert upload, real TUS request headers/6 MiB chunks/HEAD recovery, signed URL 1800 payload, recursive listing and public URL construction. These are not live Supabase Storage tests.

SQL uses minimal Storage/Auth metadata and a documented-helper compatibility fixture on disposable PostgreSQL 17.12. Its public-bucket flags and RLS checks do not prove actual HTTP public delivery, managed-helper dispatch, CDN behavior, or signed-token expiry. Actual managed helper installation is a deployment prerequisite. No PostgreSQL 18.7 test is claimed.

One initial SQL test failed because a legacy textual assertion required `public.users`, whereas PostgreSQL deparsed it as `users` under public search_path. That assertion was corrected; behavioral denial tests now supply the actual authorization evidence. Final executed suites have no failures.

## Changed files / commits

Implementation commit `c5e81f2`: Storage service/validator/transport/routes, service build/Main wiring, six Storage test classes (four source files), disposable harness, existing Storage test runner/test SQL, unchanged adopted legacy Storage migration, and new trusted-path migration. No unrelated tracked files were included. Documentation amendment, T-15F appendices and this report are committed separately.

Existing Owner baseline docs, backups, local Supabase config/temp, MusicBrainz and pending RLS edits remain untracked/unstaged as applicable. No push, merge, deployment, Cloud connection, credential provisioning, or existing database mutation occurred. All DB writes were inside newly generated disposable clusters.

## Integration instructions and remaining work

Use Java 21 and `./gradlew :service:run` without Docker. Set the existing Package 1 JWT/Play History environment and enable `STORAGE_ENABLED=true`. Configure a trusted HTTPS Storage API base/TUS endpoint, isolated server credential, separate restricted Storage JDBC login/password/URL, and a private persistent work directory. Never put passwords in JDBC URLs, scripts, Git or logs. TLS/gateway settings and role credential provisioning require a separately authorized target-specific task.

The executable local migration allowlist is chronological foundation, Auth provisioning, legacy Storage setup, RLS privileges, trusted Play History, profile update validation, trusted-recording hardening, then Package 2 Storage trusted path. MusicBrainz migrations are excluded. Do not apply the legacy Storage setup by itself. The new migration also supports a fresh Storage bucket set without that legacy draft; it fails safely if prerequisites or bucket definitions differ.

- **IMPLEMENTED AND VERIFIED locally:** validation, bounded upload workflow, version paths, CAS failure handling, journal creation, orphan detection, signed/public URL request contracts, restrictive SQL policies, dedicated JDBC isolation.
- **IMPLEMENTED BUT NOT VERIFIED live:** real Supabase uploads/TUS, downloads/public delivery, signed URL expiry, managed helper operation dispatch, server credential and managed database role provisioning.
- **PARTIAL:** crash recovery is manual inspection/reconciliation; journals are not a durable distributed transaction log. No automatic restart recovery or disk retention worker.
- **NOT IMPLEMENTED / excluded:** avatar upload, physical deletion, automatic orphan cleanup, Android integration, MusicBrainz, deployment.

Ready for PM source/local-evidence review and Package 3 planning after that review. Do not treat this as backend-wide completion or authorization to publish/migrate Cloud. A separately approved live development verification is still required before claiming Supabase Storage works end-to-end.

Official technical references: [resumable uploads](https://supabase.com/docs/guides/storage/uploads/resumable-uploads), [Storage access control](https://supabase.com/docs/guides/storage/security/access-control), [Storage operation helpers](https://supabase.com/docs/guides/storage/schema/helper-functions).
