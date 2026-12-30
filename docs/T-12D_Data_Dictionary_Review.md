# T-12D — Data Dictionary & Cross-Table Consistency Review

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Baseline:** SRS Melody v0.1 (locked), T-11B Backend Database Design, T-11E Technical Decision Register  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026; implementation TBDs retained)  
**Scope:** Design and documentation only. This document does not authorize SQL, migrations, schema changes, Supabase configuration, deployment, or application implementation.

## 1. Purpose and governing rules

This review consolidates the nine-table data dictionary and cross-table consistency findings. SRS v0.1 remains the requirements baseline and must not be edited. T-11B remains the accepted database design baseline; T-11E records approved technical decisions. Technical decisions do not grant implementation permission.

No entity, column, or feature is added or removed by this review. Any discrepancy with SRS v0.1 or a previously approved decision must be raised to the Project Owner rather than silently resolved.

## 2. Nine-table data dictionary

### 2.1 `users` — 5 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; identical to `auth.users.id`; provisioned by trusted Auth flow |
| `display_name` | TEXT | NOT NULL | Required; D-16: 3–50 characters, trimmed, Unicode, letters/numbers/spaces/common punctuation |
| `avatar` | TEXT | NULL | Optional image path/reference; exact representation remains TBD |
| `role` | TEXT | NOT NULL | Only `user` or `admin`; initial/default role is `user` |
| `created_at` | TIMESTAMPTZ | NOT NULL | Creation timestamp; default `now()` |

Constraints and behavior:
- `id` matches the Supabase Auth user ID; account deletion cascades to the profile and user-owned records.
- Trusted database provisioning creates the profile after Auth signup. Signup metadata is not trusted for assigning Admin.
- Users can read only their own profile. Users may update permitted profile fields, but cannot change `id` or `role`.
- Missing or invalid display name must cause controlled provisioning failure; no email fallback or placeholder is allowed.
- Exact allowed punctuation and exact avatar reference format remain TBD.

### 2.2 `songs` — 9 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `title` | TEXT | NOT NULL | Song title |
| `artist_id` | UUID | NOT NULL | FK to `artists.id`; primary artist |
| `album_id` | UUID | NULL | Composite FK with `artist_id` to `albums(id, artist_id)` |
| `genre_id` | UUID | NULL | FK to `genres.id` |
| `duration` | INTEGER | NOT NULL | Positive duration in milliseconds (D-01) |
| `audio_path` | TEXT | NOT NULL | Storage object path; not a permanent signed URL |
| `external_id` | TEXT | NULL | Optional external metadata identifier |
| `created_at` | TIMESTAMPTZ | NOT NULL | Creation timestamp; default `now()` |

Constraints and behavior:
- `duration > 0`.
- Artist deletion is RESTRICT while referenced.
- Album deletion sets only `album_id` to NULL, preserving `artist_id`.
- Genre deletion sets `genre_id` to NULL.
- No `cover_path` column is defined for songs.
- `external_id` remains nullable as already specified in T-11B; no additional owner decision is required for this baseline.

### 2.3 `artists` — 4 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `name` | TEXT | NOT NULL | Unique case-insensitively |
| `bio` | TEXT | NULL | Optional biography |
| `image_path` | TEXT | NULL | Optional Artist Images object path |

Constraints and behavior:
- Artist name uniqueness is case-insensitive.
- Artist deletion is RESTRICT while referenced by songs or albums.
- Artist images use the public Artist Images Storage category; writes are Admin-authorized.

### 2.4 `albums` — 5 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `title` | TEXT | NOT NULL | Album title |
| `artist_id` | UUID | NOT NULL | FK to `artists.id` |
| `release_year` | INTEGER | NULL | 1900–2100 inclusive when present (D-03) |
| `cover_path` | TEXT | NULL | Optional Album Artwork object path |

Constraints and behavior:
- Unique key on `(artist_id, title)`; case-insensitive title uniqueness is not specified.
- Unique target pair `(id, artist_id)` is required for the Song composite FK.
- Artist deletion is RESTRICT while referenced.
- Album deletion sets the referencing Song's `album_id` to NULL while preserving `artist_id`.

### 2.5 `genres` — 3 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `name` | TEXT | NOT NULL | Unique case-insensitively |
| `description` | TEXT | NULL | Optional description |

Constraints and behavior:
- Genre name uniqueness is case-insensitive.
- Genre deletion sets referencing `songs.genre_id` to NULL.

### 2.6 `playlists` — 5 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `user_id` | UUID | NOT NULL | FK to `users.id`; owner |
| `name` | TEXT | NOT NULL | Playlist name; duplicate names are allowed |
| `description` | TEXT | NULL | Optional description |
| `cover_path` | TEXT | NULL | Local Android storage path; not Supabase Storage |

Constraints and behavior:
- Playlist belongs to one user; account deletion cascades to playlists.
- Playlist deletion cascades to `playlist_songs`, not to catalog songs.
- Owner-only RLS applies. Admin does not automatically gain access to another user's private playlist.

### 2.7 `playlist_songs` — 4 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `playlist_id` | UUID | NOT NULL | FK to `playlists.id` |
| `song_id` | UUID | NOT NULL | FK to `songs.id` |
| `added_at` | TIMESTAMPTZ | NOT NULL | Time added; default `now()` |
| `position` | INTEGER | NOT NULL | Must be greater than zero |

Constraints and behavior:
- Composite PK: `(playlist_id, song_id)`; a song can appear only once in a given playlist.
- `position > 0`.
- Playlist or song deletion cascades to the junction row.
- RLS must verify ownership through the parent playlist, not trust a client-supplied playlist ID alone.

### 2.8 `favorites` — 2 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `user_id` | UUID | NOT NULL | FK to `users.id` |
| `song_id` | UUID | NOT NULL | FK to `songs.id` |

Constraints and behavior:
- Composite PK: `(user_id, song_id)`; no duplicate favorite for the same user/song pair.
- User or song deletion cascades to the favorite row.
- Owner-only RLS applies.

### 2.9 `play_history` — 4 columns

| Column | Type | Null | Rule / meaning |
|---|---|---|---|
| `id` | UUID | NOT NULL | PK; database-generated UUID |
| `user_id` | UUID | NOT NULL | FK to `users.id` |
| `song_id` | UUID | NOT NULL | FK to `songs.id` |
| `played_at` | TIMESTAMPTZ | NOT NULL | Time playback was recorded; default `now()` |

Constraints and behavior:
- Repeated plays are allowed; no uniqueness constraint on user/song.
- User deletion cascades to history.
- Song deletion is RESTRICT while history references it.
- User can read only their own history; app-level individual UPDATE/DELETE is prohibited.
- Retention is until account deletion (D-12).
- Recording threshold follows D-13: `T = min(30,000 ms, 50% × duration)`; pause and buffering are excluded; seeking over the threshold does not count as actual playback; at most one record per session; a new replay session may create a new record after threshold.

## 3. Column and entity inventory

| Table | Column count |
|---|---:|
| `users` | 5 |
| `songs` | 9 |
| `artists` | 4 |
| `albums` | 5 |
| `genres` | 3 |
| `playlists` | 5 |
| `playlist_songs` | 4 |
| `favorites` | 2 |
| `play_history` | 4 |
| **Total** | **9 tables / 41 columns** |

This inventory reflects T-11B and SRS v0.1 Appendix B.7. It is not evidence that the tables have been implemented in Supabase.

## 4. Cross-table relationships and deletion policy

| Source column(s) | Target | On delete |
|---|---|---|
| `users.id` | `auth.users.id` | CASCADE |
| `playlists.user_id` | `users.id` | CASCADE |
| `favorites.user_id` | `users.id` | CASCADE |
| `play_history.user_id` | `users.id` | CASCADE |
| `songs.artist_id` | `artists.id` | RESTRICT |
| `albums.artist_id` | `artists.id` | RESTRICT |
| `songs(album_id, artist_id)` | `albums(id, artist_id)` | SET NULL on `album_id` only |
| `songs.genre_id` | `genres.id` | SET NULL |
| `playlist_songs.playlist_id` | `playlists.id` | CASCADE |
| `playlist_songs.song_id` | `songs.id` | CASCADE |
| `favorites.song_id` | `songs.id` | CASCADE |
| `play_history.song_id` | `songs.id` | RESTRICT |

The composite FK ensures that when a Song has an Album, the Song's primary Artist matches that Album's Artist. The Album target pair `(id, artist_id)` must be unique. If an Album is deleted, only `songs.album_id` is set to NULL; `songs.artist_id` remains unchanged.

## 5. Constraint and default consistency

### Primary and unique keys

- Single-column PK `id`: `users`, `songs`, `artists`, `albums`, `genres`, `playlists`, `play_history`.
- Composite PK: `playlist_songs(playlist_id, song_id)`; `favorites(user_id, song_id)`.
- Case-insensitive unique names: `artists.name`, `genres.name`.
- Unique album key: `albums(artist_id, title)`.
- Composite target unique key: `albums(id, artist_id)`.
- No unique constraint on playlist name or play-history user/song pairs.

### CHECK and NULL rules

- `users.role IN ('user', 'admin')`.
- `songs.duration > 0`.
- `albums.release_year` is NULL or between 1900 and 2100 inclusive.
- `playlist_songs.position > 0`.
- NOT NULL and nullable attributes are listed in the individual data dictionary sections above.
- Display-name validation follows D-16; exact punctuation rule remains TBD and must not be guessed into a final regex.

### Defaults and UUID

- Database-generated UUID applies to table-generated IDs; `users.id` instead equals `auth.users.id`.
- Database-generated UUIDs use `gen_random_uuid()` (D-18); `users.id` remains identical to `auth.users.id` and is not independently generated.
- `users.role` defaults to `user`.
- `users.created_at`, `songs.created_at`, `playlist_songs.added_at`, and `play_history.played_at` default to `now()`.
- Other defaults must not be invented beyond the SRS/T-11B baseline.

## 6. RLS consistency summary

The following is the approved design matrix, not evidence of deployed policies.

| Table | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| `users` | Own profile only | Trusted provisioning | Own permitted profile fields; not role/id | Not through app; Auth deletion cascades |
| `songs` | Authenticated users | Admin only | Admin only | Admin only, subject to FK restrictions |
| `artists` | Authenticated users | Admin only | Admin only | Admin only, subject to FK restrictions |
| `albums` | Authenticated users | Admin only | Admin only | Admin only, subject to FK actions |
| `genres` | Authenticated users | Admin only | Admin only | Admin only, subject to FK actions |
| `playlists` | Owner only | Own rows only | Owner only; cannot transfer ownership | Owner only |
| `playlist_songs` | Through owned playlist | Through owned playlist | Through owned playlist | Through owned playlist |
| `favorites` | Owner only | Own rows only | Not required | Owner only |
| `play_history` | Owner only | Own row after D-13 threshold | Not through app | Not through app |

Admin catalog privileges do not automatically provide access to private user playlists, favorites, profiles, or play history. Ownership must be enforced using authenticated identity and RLS; Android-side filtering alone is insufficient. Service-role secrets must not be included in the Android application or public repository.

## 7. Storage mapping consistency

| Data | Database reference | Storage category | Access design |
|---|---|---|---|
| Song audio | `songs.audio_path` | Catalog Audio | Private; authenticated access and Storage RLS; signed URL strategy |
| Album artwork | `albums.cover_path` | Album Artwork | Public read; Admin-authorized writes |
| Artist image | `artists.image_path` | Artist Images | Public read; Admin-authorized writes |
| User avatar | `users.avatar` | Exact mapping TBD | Representation and access TBD |
| Playlist cover | `playlists.cover_path` | Android internal storage | Local path; not a Supabase bucket |

Approved file limits (D-06): MP3 20 MB/file, WAV 50 MB/file, Album Artwork 5 MB/file, Artist Images 5 MB/file. Files over 6 MB use resumable upload. Approved MIME allowlist (D-07): `audio/mpeg`, `audio/wav`, `image/jpeg`, `image/png`, `image/webp`; validation must consider MIME type, extension, and file content, with no wildcard MIME.

Signed URLs are used for Catalog Audio; public URLs for Album Artwork and Artist Images. Store object paths, not permanent signed URLs. Exact bucket names, private audio read details, signed URL expiry/refresh, avatar mapping, and orphan-object cleanup remain TBD. This review does not configure or verify Storage.

## 8. Unresolved items and ownership

| Item | Current status | Must be resolved before |
|---|---|---|
| UUID database function/default | Resolved by D-18: `gen_random_uuid()` for database-generated table IDs; `users.id` mirrors `auth.users.id` | Schema/migration implementation |
| Final names of three Storage buckets | TBD | Storage configuration |
| Private audio read details | TBD | Storage policy and playback integration |
| Signed URL expiry and refresh | TBD | Playback integration |
| Custom SMTP provider/domain | TBD | Auth configuration |
| Centralized MusicBrainz rate-limit mechanism and cache/retry details | TBD | Metadata integration |
| Playback session and seek accounting details | TBD | Play-history implementation |
| Benchmark dataset/endpoints/duration | TBD | Performance acceptance testing |
| Exact allowed display-name punctuation | TBD | Final validation implementation |
| First Admin operational procedure | TBD | Admin bootstrap |
| Storage orphan cleanup | TBD | Storage lifecycle implementation |
| Avatar path/reference format | TBD | Profile image integration |
| Song external ID | Nullable per T-11B | No blocker for current data dictionary |

TBDs are intentionally preserved. Resolving a TBD must not silently alter an approved decision or SRS requirement; any scope/decision change requires Project Owner approval.

## 9. Review findings

1. The nine-table / 41-column inventory matches the accepted T-11B data dictionary.
2. The relationship graph and deletion behavior are consistent with T-11B.
3. The Artist–Song–Album composite FK is required to enforce artist matching when a Song has an Album.
4. RLS separates public authenticated catalog reads from owner-only personal data and Admin-only catalog writes.
5. Storage references are consistent with the approved three-category strategy; unresolved URL and lifecycle details remain explicitly TBD.
6. `songs.external_id` is already `TEXT NULL` in T-11B and does not require a new decision.
7. This review is design documentation only; no implementation state is inferred.

## 10. Acceptance criteria and PM disposition

- [x] Nine tables and 41 columns are inventoried without adding/removing schema attributes.
- [x] PK, FK, unique keys, checks, nullability, and documented defaults are consolidated.
- [x] Cross-table relationships and deletion policies are consolidated.
- [x] RLS design and Storage mapping are cross-checked against T-11B/T-11E.
- [x] Unresolved TBDs are retained and assigned to their relevant future phases.
- [x] No SRS v0.1 changes or scope expansion are proposed.
- [x] Project Owner final review and acceptance of this document (29 December 2026).

**PM disposition:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION (29 December 2026), with unresolved TBDs carried forward. Acceptance does not authorize implementation.

## 11. Authorization boundary

This document does not authorize:
- SQL creation or execution;
- migration creation or application;
- Supabase schema, Auth, RLS, or Storage changes;
- deployment or application-code changes;
- merge of this documentation PR.

Any implementation work requires a separate task, explicit scope, and approval. GitHub remains the source of truth for repository changes.


## Owner Acceptance Record — 29 December 2026

The Project Owner accepted this document as a design/documentation baseline on 29 December 2026, with no additional notes. This acceptance does not resolve documented TBDs, satisfy implementation readiness gates, or authorize SQL, migrations, Supabase changes, deployment, or application implementation. The locked SRS Melody v0.1 and accepted T-11B baseline remain unchanged.
