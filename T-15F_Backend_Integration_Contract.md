# T-15F — Implemented Backend Integration Contract

Package 1, local implementation; no deployment or live Supabase verification.

Supabase remains the catalog/profile/library backend. Existing Android consumers use `rest/v1/songs`, `artists`, `albums`, `genres`, `users`, `playlists`, `playlist_songs`, `favorites`, and read-only `play_history`, with bearer access tokens and the publishable apikey. Database RLS and column privileges apply. Clients can update only `display_name` and `avatar` on their own profile.

## Trusted recording service

`GET /health` returns 200 text `ok` (liveness only, no database health guarantee).

`POST /api/v1/play-history` requires `Authorization: Bearer <access token>` and `Content-Type: application/json`.

Request: `{"song_id":"UUID","session_id":"UUID"}`. Unknown fields, including `user_id`, are rejected. User identity comes only from the verified JWT subject. Signature algorithm is pinned to explicitly configured RS256 or ES256, with required issuer, audience, expiration and UUID subject.

Success JSON fields: `id`, `user_id`, `song_id`, `session_id`, `played_at`, `created`.

- 201: new record, `created=true`.
- 200: identical retry, `created=false`, same ID and original timestamp.
- 400: `{"error":"invalid_request"}` or `invalid_uuid`.
- 401: `{"error":"unauthorized"}`.
- 409: `{"error":"session_conflict"}` for session reuse with different user/song.
- 503: `{"error":"recording_unavailable"}` for database/internal failure (details not returned).

The database role is `melody_ktor_login`; it calls the parameterized private recording function. The wrapper serializes requests per session before determining insert versus retry. Original history rows and nullable historical session IDs remain intact. Direct client history writes remain denied.

Android must generate one session UUID per playback session and send a recording request only after D-13 actual playback threshold: min(30,000 ms, half song duration), excluding pause/buffering and seek jumps. Retry with the same session ID. Android playback implementation is outside this package; the service cannot prove audio was listened to.

## Native configuration

Java 21 and Gradle wrapper, no Docker. Run `./gradlew :service:run` after supplying:

- `JWT_ISSUER`, `JWT_AUDIENCE`: explicit expected values verified by the Owner against the project.
- `JWT_ALGORITHM`: `RS256` or `ES256` only.
- `JWT_PUBLIC_KEY_PEM`: trusted public verification key in X.509 PEM format. No private key is needed by the service.
- `DB_URL`: JDBC PostgreSQL URL, with appropriate SSL mode for the authorized target. Do not embed passwords in the URL.
- `DB_USERNAME`: exactly `melody_ktor_login`.
- `DB_PASSWORD`: separately provisioned role credential; never place in source control.
- `PORT`: optional, default 8080; bind address is loopback only.

No production defaults or live signing configuration are assumed. Key rotation currently requires updating the public key and restarting the service. HS256 is deliberately unsupported; if the actual project requires it, verification support must be reviewed before live integration. No request/token logging plugin is installed. Keep credentials out of shell history and logs.

Storage and MusicBrainz migrations are not part of the approved executable migration set. Run repository test harnesses, not a blind apply of every migration in the directory.

## Package 2 implemented Storage contract — superseding addendum

The explicit Package 2 task resolves the earlier Storage TBDs. This addendum supersedes older conflicting Storage expiry/refresh/upload statements above. Package 1's approved Ktor support service remains in place; Supabase PostgREST is still the primary catalog/library API. MusicBrainz remains inactive. See `docs/T-15_PACKAGE_2_STORAGE_DECISION_AMENDMENT.md` for H-01–H-12 and authority.

Enable Storage routes with `STORAGE_ENABLED=true`. Additional environment settings: `STORAGE_DB_URL`, `STORAGE_DB_USERNAME=melody_storage_login`, `STORAGE_DB_PASSWORD`, `STORAGE_API_URL` (trusted HTTPS base ending `/storage/v1`), `STORAGE_TUS_URL` (trusted direct Storage HTTPS URL ending `/storage/v1/upload/resumable`), `STORAGE_SERVICE_ROLE_KEY` (isolated server-side legacy service-role JWT), and `STORAGE_WORK_DIR` (private persistent directory, mode 0700). Supply existing Package 1 JWT configuration. Start with `./gradlew :service:run`. No credential belongs in Git or Android.

- `POST /api/v1/catalog-files/{kind}/{id}`: bearer JWT, current database Admin role required; kind=`audio|artwork|artist`, id=existing catalog UUID. Raw binary request body; Content-Type=allowlisted MIME, `X-File-Name`=safe original basename used only for validation, `X-Expected-Path`=current path or `none` for SQL NULL. 200 response: `operation_id`, `bucket`, `object_path`, `previous_path`. A stale reference returns 409. Multipart is not accepted. Only supported static JPEG/PNG/WebP, MP3 Layer III, and PCM/IEEE-float WAV are accepted after content validation. Unsupported codec/animated variants are rejected.
- `POST /api/v1/songs/{id}/audio-url`: bearer JWT reverified on every request, current user must still exist. 200 `{url,expires_in:1800}` with `Cache-Control: no-store`. Refresh calls the same endpoint; on 401 refresh the Auth session/re-authenticate before retry; on 502/503 retry with backoff. Never persist the URL in a catalog row. Client direct signing is denied by an operation-aware restrictive gate.
- `GET /api/v1/catalog-files/{kind}/{id}/public-url`: public artwork/artist URL only; `audio` is rejected.
- `GET /api/v1/storage/orphan-candidates/{kind}`: Admin only; returns bucket, candidates, `deletion_performed=false`. Results are advisory snapshots, not deletion authorization.

Errors use `{error:code}` without internal details. Codes: 400 invalid filename/kind/UUID, 401 unauthorized, 403 admin_required, 404 catalog_record_not_found/file_not_found, 409 reference_conflict/unsafe_stored_path, 413 file_too_large, 415 unsupported_media_type, 422 empty_file/invalid_media_content, 428 expected_path_required, 429 upload_capacity_reached, 502 upload/signing failure, 503 database/storage unavailable. A connection/commit uncertainty can require manual reconciliation even when the caller receives an error.

Limits: MP3 20 MiB, WAV 50 MiB, artwork and artist image 5 MiB. Audio >6,000,000 bytes uses TUS with 6 MiB chunks, offset validation, bounded HEAD-based retry, and no upsert. Request concurrency is two validations per process, body copied in bounded chunks to private temporary files, images limited to 16 million pixels. Temporary media files are removed on completion/failure; an abrupt process crash may leave temporary files for operator inspection.

Replacement never deletes or overwrites the old object. If upload succeeds but reference update fails, retain the object and private operation journal for reconciliation. Check current DB references before considering cleanup; this package has no physical deletion endpoint and performs no automatic cleanup. Unknown commit results must be resolved by reading the DB, not blindly deleting the uploaded object. Journal states are `pending`, `upload_uncertain`, `uploaded`, `reference_uncertain`, `attached`; journals contain no signed URL, token or credential. Back up the private journal directory separately and monitor disk use. This is not a distributed transaction or automatic restart-resume worker.

Local verification uses PostgreSQL metadata/Auth fixtures, media decoders, real restricted-role JDBC, and a loopback mock Storage server. Live Supabase Storage/API delivery, gateway credentials and managed operation helper behavior are NOT VERIFIED. Migration must fail if the helper is absent. Do not deploy either Storage migration in isolation without reviewing the full approved allowlist and final restrictive policies.
