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
