# T-15 Package 3 — Android and Backend Integration Report

## Task and repository

- Task: T-15 Package 3 — Android and Backend Integration
- Repository: `0136_MelodyApp`
- Branch: `feature/melody-full-implementation`
- Source commit: `f7c5f68217cce401bbce5ab495391845c8e30a35` (`feat: integrate Android catalog playback and history`)
- Status: **PARTIAL — implemented locally and unit/build verified; live integration and actual-device playback are not verified.**

## Implemented

- Existing Supabase Auth, PostgREST catalog, user profile, playlist, favorites and Play History reads remain in use. Existing auth-state route guard and UI state flows remain in place.
- Added a separate HTTPS-only Ktor URL setting (`ktor.url`) in `local.properties`/`BuildConfig`, a Retrofit client without the Supabase API-key interceptor, and Ktor DTO/API mappings.
- Catalog requests continue to use the active Supabase access token. Ktor audio URL, public artwork URL, and trusted Play History requests use the active bearer token. A Ktor 401 causes the session manager to attempt a refresh and retry once.
- Added public artwork URL retrieval using `GET /api/v1/catalog-files/{kind}/{id}/public-url`. Album and artist search results and album-associated home songs use the public URL with loading/fallback image states.
- Added Media3 ExoPlayer playback, play/pause/close controls, audio URL acquisition, in-memory URL use only, and one signed-URL renewal attempt after a playback error. A renewed URL resumes from the prior media position. No audio URL is stored in a catalog row or persistent storage.
- Added D-13 playback accounting. It counts progressing media position only while ExoPlayer reports `isPlaying`, resets its sample on pause/buffering state changes and position discontinuities, rejects jumps larger than elapsed playback time, uses `min(30,000 ms, song.duration / 2)`, and emits once per playback session. Playback starts create a UUID session ID. Network retry reuses the same song/session pair; the body has no `user_id`.
- A replay after `STATE_ENDED` receives a new session ID. User logout/session loss stops playback.
- Ktor URL validation rejects blank, non-HTTPS, credential-bearing, query-bearing, fragment-bearing and invalid URLs. `local.properties` itself was not changed.

## Files changed

The source commit changes 27 files:

- `app/build.gradle.kts`, `gradle/libs.versions.toml`
- `local.properties.example`, `README.md`
- Android Ktor configuration and DI under `app/src/main/java/com/example/melody/core/`
- `data/remote/playback/PlaybackApi.kt`
- `data/repository/playback/PlaybackRepository.kt`
- `data/session/AuthSessionManager.kt` and `AuthSessionManagerImpl.kt` (explicit refresh after Ktor 401)
- Catalog, Home, Search, Library, navigation, shell, and Activity wiring
- New `feature/player/PlaybackBar.kt`, `PlaybackManager.kt`, `PlaybackThresholdTracker.kt`, and `PlaybackViewModel.kt`
- New tests for Ktor config, playback API/repository, and threshold tracker, plus the auth test double update

This report is the only additional documentation file. No backend repository, SRS, Supabase configuration, or Cloud database was changed.

## Verification performed

Command:

```bash
./gradlew :app:testDebugUnitTest :app:assembleDebug
```

Result: **BUILD SUCCESSFUL**. JUnit XML shows 108 tests, 0 failures, 0 errors, 0 skipped. The Debug APK was assembled at `app/build/outputs/apk/debug/app-debug.apk` (16,339,136 bytes at verification time). Android reported that `libandroidx.graphics.path.so` could not be stripped and packaged it as-is; build still succeeded.

Coverage added in this package:

- Signed URL and Play History JSON response mapping.
- Bearer token headers and Play History request body without `user_id`.
- Public artwork URL response/path mapping.
- Signed URL endpoint 401 refresh and retry.
- Play History 503 retry with the same `session_id`.
- D-13 threshold, pause/resume, seek discontinuity, one-shot record threshold, and one URL renewal attempt per playback session.
- HTTPS Ktor configuration validation.

Existing UI state tests and existing catalog/auth tests ran as part of the same unit suite. `git diff --check` passed before the source commit.

## Not verified / limitations

- Tests use local MockWebServer and pure tracker tests. No request was made to Supabase Cloud or a live Ktor server; live authentication, RLS, Storage delivery, signed URL expiry, token refresh against Supabase, and backend response compatibility remain **NOT VERIFIED**.
- No emulator/device test was run. ExoPlayer event sequencing, real decoded playback, position discontinuity handling, and expiry recovery against a real HTTP media source remain **IMPLEMENTED BUT NOT VERIFIED** on device. Tracker unit tests establish the accounting logic, not the complete device behavior.
- The repository's `T-15F_Backend_Integration_Contract.md` is marked DRAFT/PENDING PM REVIEW. Its Package 2 addendum and the inspected Package 1/2 source/report provided the concrete routes used here. The locked SRS v0.1 final PDF/source was not available in either inspected workspace, so full requirement-by-requirement SRS verification is **NOT VERIFIED**. The SRS was not changed.
- `ktor.url` must identify an HTTPS endpoint reachable by the Android device. The backend's local service execution instructions do not by themselves establish a device-reachable HTTPS endpoint. No live endpoint or environment configuration was supplied/verified.
- Existing favorite/playlist/profile/library screens continue to depend on PostgREST and its RLS. They were not tested against the live project.

## Run locally

1. Copy `local.properties.example` to `local.properties` if needed and preserve the existing `sdk.dir` entry.
2. Set `supabase.url`, a Supabase Publishable Key in `supabase.publishableKey`, and an HTTPS, device-reachable Ktor base URL in `ktor.url`. Do not put a service-role key, backend DB password, or other server secret in Android configuration.
3. Run `./gradlew :app:testDebugUnitTest :app:assembleDebug` for local unit/build verification.
4. Install/run only after a permitted development environment and reachable HTTPS Ktor endpoint are configured. No install or live connection was performed for this task.

## Git and scope

- Source commit: `f7c5f68217cce401bbce5ab495391845c8e30a35`
- No push, merge, deployment, Cloud operation, or backend repository edit.
- Existing untracked `.DS_Store` files were left untouched and were not staged or committed.
