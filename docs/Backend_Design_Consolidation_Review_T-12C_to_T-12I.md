# Backend Design Consolidation and Review — T-12C to T-12I

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** ACCEPTED BY PROJECT OWNER — DESIGN DOCUMENTATION  
**Review date:** 29 December 2026  
**Purpose:** Consolidate backend design artifacts, GitHub review state, consistency findings, and gates before implementation  
**Governing baseline:** Locked SRS Melody v0.1, accepted T-11B design baseline, and approved technical decisions

## 1. Executive Summary

T-12C through T-12I have produced a set of backend preparation and design documents. The repository evidence confirms that these artifacts exist in GitHub branches and pull requests. This does not mean every design has been formally accepted, nor does it mean backend implementation is complete.

Current recommendation:
1. Preserve SRS v0.1 and T-11B as governing baselines.
2. Record T-12D through T-12I as accepted design/documentation baselines by the Project Owner on 29 December 2026, with no additional notes.
3. Keep implementation-critical TBDs and readiness gates open; acceptance is not implementation authorization.
4. Track GitHub PR state separately from design acceptance; PR merge still requires separate authorization.
5. Prepare bounded implementation task proposals with exact scope, migration/file targets, test plans, and approval boundaries; implementation still requires separate authorization.

No SQL, migration, Auth trigger, RLS policy, Storage bucket, source-code integration, or Supabase configuration is authorized by this consolidation document.

## 2. Governing Baselines and Non-negotiable Constraints

- SRS Melody v0.1 remains locked; do not edit or silently replace it with another version.
- T-11B remains the accepted nine-table database/RLS design baseline.
- Approved decisions D-01 through D-28 remain binding within their approved scope.
- No table, column, feature, endpoint, service, or architecture change without explicit approval.
- Supabase development project already selected remains the only target; do not create or modify another Supabase project.
- Supabase CLI versioned migrations are required for future schema changes.
- No local Supabase Stack/Docker in the initial workflow; pgAdmin is not part of the initial workflow.
- GitHub is the source of truth for repository state. Implementation claims require commits, diffs, tests, and relevant deployment evidence.
- Design approval is not implementation authorization. Implementation, Supabase changes, and merge require separate explicit authorization.

## 3. Artifact Inventory and GitHub State

Repository: `Yuratama1/0136_API_MelodyApp`

Snapshot retrieved on 29 December 2026:

| PR | Task/artifact | Current GitHub state | Review evidence | PM interpretation |
|---|---|---|---|---|
| #1 | T-12C-R16 Restore Validation | Closed, merged | No review submission recorded | Documentation is in main; scope remains limited to the tested archive |
| #2 | T-12D Data Dictionary | Open; mergeable; clean | Owner acceptance recorded in this document | Design accepted; PR merge pending separate authorization |
| #3 | T-12E Constraints and Index Strategy | Open; mergeable; clean | Owner acceptance recorded in this document | Design accepted; PR merge pending separate authorization |
| #4 | T-12F Auth/Profile Provisioning | Open; mergeable; clean | Owner acceptance recorded in this document | Design accepted with TBDs retained; PR merge pending separate authorization |
| #5 | T-12G RLS Policy Specification | Open; mergeable; clean | Owner acceptance recorded in this document | Design accepted with security TBDs retained; PR merge pending separate authorization |
| #6 | T-12H Storage/File Access | Open; mergeable; clean | Owner acceptance recorded in this document | Design accepted with Storage TBDs retained; PR merge pending separate authorization |
| #7 | T-12I Backend Readiness | Open; mergeable; clean | Owner acceptance recorded in this document | Readiness document accepted; PR merge pending separate authorization |

**Important GitHub status correction:** The latest API snapshot reports PRs #2–#7 as `mergeable=true` and `mergeable_state=clean`. Earlier messages reported `mergeable=false`; that was a prior/inconclusive snapshot and is superseded by this later API check. Mergeability only indicates GitHub sees no current merge conflict; it is not review approval or authorization to merge.

PR #1 is merged. Its restore test did not validate non-empty table data or full Supabase recovery.

## 4. Document Roles and Dependencies

| Artifact | Purpose | Depends on |
|---|---|---|
| T-12C-R16 | PostgreSQL restore validation evidence | Existing public-schema backup archive and local PostgreSQL 17.12 |
| T-12D | Nine-table data dictionary, 41-column inventory, relationships, defaults, and mapping | SRS v0.1, T-11B, T-11E decisions |
| T-12E | PK/UNIQUE/CHECK/FK, composite FK, deletion actions, and index strategy | T-11B, T-11E, T-12D |
| T-12F | Supabase Auth signup and trusted profile provisioning | T-11B, D-10, D-16, D-17, D-18 |
| T-12G | RLS policy behavior and privilege boundaries | T-11B, T-12D, T-12F |
| T-12H | Storage bucket categories, access, URL, validation, and lifecycle | T-11B, D-05–D-09, T-12D |
| T-12I | Cross-component readiness, security, performance, test gates, and known gaps | T-12C through T-12H and D-10–D-28 |

These artifacts are related but are not all implementation-ready. T-12I is a readiness assessment, not a declaration that backend is ready for production.

## 5. Cross-document Consistency Review

### 5.1 Database structure and data dictionary

- T-12D records the nine-table baseline and 41-column inventory.
- T-12E must not add or remove tables/columns.
- `users.id` mirrors `auth.users.id`; other primary table IDs use database-generated UUIDs via D-18 `gen_random_uuid()`.
- Timestamp defaults must remain consistent with the baseline: `users.created_at`, `songs.created_at`, `playlist_songs.added_at`, and `play_history.played_at` use `now()`.
- `songs.duration` is positive INTEGER milliseconds.
- `albums.release_year` is NULL or 1900–2100 inclusive.
- Playlist and favorites junction composite primary keys remain unchanged.
- `users.avatar` remains optional; its exact representation and access mapping are unresolved.

**Review note:** Project Owner accepted T-12D through T-12I on 29 December 2026. T-12E's dependency on T-12D was checked as part of the combined review.

### 5.2 Composite foreign key and deletion behavior

- The composite FK `songs(album_id, artist_id) -> albums(id, artist_id)` ensures the Song's primary Artist matches its Album's Artist.
- Album requires a unique referenced pair `(id, artist_id)`.
- `songs.album_id` remains nullable.
- Deleting an Album must set only `songs.album_id` to NULL and preserve `songs.artist_id`.
- Song deletion remains restricted while Play History references it.
- Artist deletion remains restricted while Songs or Albums reference it.

**Implementation gate:** The exact PostgreSQL declaration for a composite FK with a column-specific SET NULL action must be validated against the selected PostgreSQL version in a disposable test before any production migration. Do not replace this behavior with a broader SET NULL that clears `artist_id`.

### 5.3 Auth and profile provisioning

- Signup metadata supplies the display name; trusted database-side provisioning validates it.
- Profile ID equals Auth ID.
- Initial role is always `user`; signup cannot set Admin.
- Missing/invalid display name must fail provisioning; no email fallback or placeholder.
- Provisioning failure must not leave an Auth account that the app treats as ready without a valid profile.

Open design details remain: exact metadata key, punctuation allowlist, Unicode length semantics, whitespace normalization, function privilege model, secure search_path, EXECUTE grants, retry/duplicate handling, and Android readiness/error behavior.

### 5.4 RLS and SQL privileges

- Catalog SELECT is for authenticated users; catalog writes are Admin-only.
- A user can read only their own profile.
- Playlists, playlist_songs, favorites, and play_history are owner-scoped.
- Admin does not automatically read private user data.
- User cannot update their own role.
- Play History cannot be individually updated/deleted through the app.

**Critical distinction:** RLS row predicates alone do not restrict which columns a user may update. The implementation design must specify column-level privileges or a trusted update mechanism so a user cannot change `users.role`. Admin role checking must avoid recursive RLS and must not trust user-editable metadata. Play History threshold D-13 needs trusted enforcement; an ownership INSERT policy alone does not prove playback threshold compliance.

### 5.5 Storage and file access

- Catalog Audio: private, authenticated/authorized read, Signed URL.
- Album Artwork and Artist Images: public read, Admin-only write/update/delete.
- Database stores object path, not permanent Signed URL.
- Playlist cover stays on Android Internal Storage.
- File limits: MP3 20 MB, WAV 50 MB, album artwork 5 MB, artist image 5 MB.
- Files above 6 MB use resumable upload.
- MIME allowlist and extension/content validation are required.

Open details remain: physical bucket names, object naming, exact byte limits, Signed URL expiry/refresh, file signature enforcement location, replacement strategy, upload/reference consistency, orphan cleanup, avatar mapping, and cache invalidation.

### 5.6 External metadata and performance

- MusicBrainz is metadata lookup only, not the primary catalog database or audio streaming provider.
- Centralized rate limit is at least 1.1 seconds between requests; no concurrent requests that violate the limit.
- User-Agent identifies Melody and version; HTTP 503 uses exponential backoff with jitter; caching is required.
- Centralized mechanism, cache TTL, and retry limit remain TBD.
- D-14 values are targets, not measured results: database simple query P95 ≤300 ms, API read P95 ≤1,000 ms, API write P95 ≤1,500 ms, API error rate <1%, 20 virtual users.
- Benchmark dataset, endpoints, duration, tooling, and environment must be defined before claiming acceptance.

## 6. T-12C Backup/Restore Evidence Boundary

The merged T-12C-R16 documentation establishes:
- A public-schema custom-format backup archive was created and its archive structure verified.
- The archive contained the `albums` and `songs` tables with zero rows in both table-data entries.
- Restore to a disposable local PostgreSQL 17.12 database was successful for those archive contents.
- Restored table ownership and four constraints were checked.

It does **not** establish:
- Restore of non-empty table data.
- Full Supabase recovery.
- Auth users/configuration, Storage configuration or file bytes, project settings, or other services/schemas.
- A production disaster-recovery procedure.

Do not describe this as a full Supabase backup or a complete recovery drill.

## 7. Consolidated Open Decisions

| ID | Area | Open decision | Must be resolved before |
|---|---|---|---|
| C-01 | Auth | Exact signup metadata key | Auth trigger implementation |
| C-02 | Auth | Display-name punctuation, Unicode length, whitespace normalization | Final display-name validator |
| C-03 | Auth | Trigger function owner, privilege model, search_path, EXECUTE grants | Auth trigger implementation |
| C-04 | Auth | Retry/duplicate provisioning and safe error behavior | Auth trigger implementation |
| C-05 | RLS | Trusted Admin role helper/claim without recursion | Admin RLS policies |
| C-06 | RLS | Column-level protection for users.role | Profile update policy |
| C-07 | RLS | FORCE RLS and minimum SQL/API role privileges | RLS deployment |
| C-08 | Play History | Trusted insertion and D-13 threshold/session enforcement | Play History implementation |
| C-09 | Storage | Final physical names for three buckets | Storage implementation |
| C-10 | Storage | Object naming/path conventions and byte-level limits | Upload implementation |
| C-11 | Storage | Signed URL expiry and refresh/retry behavior | Audio playback integration |
| C-12 | Storage | Trusted content/signature validation mechanism | Upload implementation |
| C-13 | Storage | Replacement, partial-failure, and orphan-object cleanup | Storage lifecycle implementation |
| C-14 | Profile | users.avatar representation and access mapping | Avatar integration |
| C-15 | MusicBrainz | Centralized rate-limit mechanism, cache TTL, retry limit | Metadata integration |
| C-16 | Performance | Dataset, endpoints, duration, tooling, network/environment | Performance acceptance test |
| C-17 | Recovery | Non-empty data restore and broader recovery coverage | Higher-confidence recovery readiness |
| C-18 | Integration | Per-feature Android–Supabase request/response/error contracts | Feature integration implementation |
| C-19 | Operations | Admin-first provisioning runbook and secret-handling procedure | Admin operational setup |

These items are not silently resolved by this review. Any choice that changes an approved decision or baseline requires PM and Project Owner approval.

## 8. Recommended Implementation Sequence — Planning Only

This is a proposed order, not implementation authorization:

1. **Gate 0 — Design acceptance:** T-12D–T-12I have been accepted as design/documentation baselines; resolve only the TBDs that block the first bounded implementation task.
2. **Gate 1 — Migration foundation:** versioned migration framework, schema baseline, constraints, composite FK, and indexes justified by approved design.
3. **Gate 2 — Auth/profile provisioning:** trusted trigger/function, D-16 validation, signup failure behavior, and tests.
4. **Gate 3 — RLS and privileges:** identity/role helper, owner-scoped policies, column-level role protection, and negative access tests.
5. **Gate 4 — Storage:** buckets, Storage policies, file validation, object paths, signed/public URL behavior, and lifecycle tests.
6. **Gate 5 — Integration and verification:** Android contracts, MusicBrainz mechanism, Play History enforcement, performance benchmark, and recovery evidence.

Each gate must be broken into bounded tasks with exact files/migrations, preconditions, acceptance criteria, verification commands/tests, and rollback/forward-fix plan. Project Owner approval is required before the relevant changes.

## 9. Review Findings and PM Recommendation

### Findings

1. The GitHub PR snapshot recorded in this document reports PR #2–#7 as open, mergeable, and clean; this is a dated snapshot and must be rechecked before any merge decision.
2. Project Owner design acceptance recorded on 29 December 2026 is separate from GitHub PR review/merge state. Mergeability is not authorization to merge.
3. T-12D–T-12I are accepted as design/documentation baselines, but several implementation-critical TBDs remain.
4. RLS role/column authorization and Play History threshold enforcement are the most important security gaps to settle before those policies are implemented.
5. Auth provisioning transaction/failure behavior must be tested before signup integration is considered complete.
6. Storage lifecycle and private audio URL behavior must be resolved before playback/upload integration.
7. T-12C restore evidence is useful but narrowly scoped and must not be overclaimed.

### PM recommendation

- Keep SRS v0.1 and T-11B unchanged.
- T-12D through T-12I are accepted as design/documentation baselines by the Project Owner on 29 December 2026.
- Preserve C-01–C-19 as open implementation decisions; resolve each according to the gate it blocks, without forcing unrelated decisions prematurely.
- Do not merge PRs solely because they are mergeable.
- Do not begin schema/Auth/RLS/Storage implementation until the Project Owner explicitly approves the specific implementation task.

**Disposition:** ACCEPTED BY PROJECT OWNER on 29 December 2026. T-12F/T-12G/T-12H retain their documented TBDs and implementation gates; acceptance does not mean implementation-ready.

## 10. Acceptance Criteria

- [ ] PR inventory and status are checked against GitHub.
- [ ] SRS v0.1 and T-11B remain governing baselines.
- [ ] T-12D through T-12I roles and dependencies are clear.
- [ ] Cross-document consistency findings are recorded.
- [ ] Open decisions are assigned to the correct implementation gate.
- [ ] T-12C restore limitations are stated accurately.
- [ ] Implementation sequence is marked planning-only.
- [ ] No merge, SQL, migration, Supabase change, or implementation action is authorized by this document.

## 11. Authorization Boundary

This document is a review artifact only. It does not authorize:
- Merging PR #2–#7.
- Creating or executing SQL migrations.
- Changing database schema, constraints, indexes, RLS, SQL privileges, Auth, or Storage.
- Uploading/deleting data or objects.
- Changing Supabase project settings or deploying.
- Changing Android source code or adding new features.

Each action requires explicit Project Owner approval in its own bounded task.

## 12. Document History

| Version | Description |
|---|---|
| v0.1 | Initial consolidation review for T-12C–T-12I and Project Owner decision |
| v0.2 | Recorded Project Owner acceptance of T-12D–T-12I on 29 December 2026; implementation TBDs and authorization boundaries retained |


## T-14 Documentation Reconciliation Record

On 30 December 2026, the repository documentation was reconciled to reflect the Project Owner's 29 December 2026 acceptance of T-12D through T-12I. Their individual status/disposition records now state design/documentation acceptance while retaining unresolved TBDs and implementation authorization boundaries. D-20-R1 is recorded as the active workflow decision by reference to the Project Owner-approved T-12B-R6 amendment. No SRS v0.1 or T-11B content was changed. No SQL, migration, Auth, RLS, Storage, Supabase configuration, deployment, or application implementation was performed.
