# Package 2 — Storage Decision Amendment

Authority: explicit PM implementation decisions in the current T-15 Backend Completion Package 2 assignment. Applies to local source and testing; no Cloud/deployment authorization. SRS, T-11B and T-11E remain unchanged. This amendment resolves the implementation details previously retained as H-01–H-12 in accepted T-12H. It does not retroactively claim a live configuration or PM acceptance of the resulting code.

| Decision | Resolution implemented |
|---|---|
| H-01 | `catalog-audio` private; `album-artwork`, `artist-images` public |
| H-02 | `<catalog UUID>/<random version UUID>.<validated extension>`; raw filename never becomes object path |
| H-03 | Ktor requests audio signed URL with `expiresIn=1800` seconds; no persistent signed URL field |
| H-04 | Every refresh calls the authenticated audio-url endpoint with a newly checked bearer token and current user lookup; no expired-URL fallback |
| H-05 | Ktor validates before upload; even authenticated Admin direct Storage writes are denied by restrictive policies; Admin comes from database role lookup |
| H-06 | 1 MiB=1,048,576 bytes: MP3 20 MiB, WAV 50 MiB, artwork/images 5 MiB. Conservatively use TUS for audio >6,000,000 bytes, covering either MB interpretation. TUS chunk size is exactly 6 MiB except final chunk |
| H-07 | Upload a fresh version; never upsert the active path |
| H-08 | Validate, upload, compare-and-swap the catalog reference; reject stale expected references with 409 |
| H-09 | Admin-only recursive paginated orphan-candidate inventory; no automatic or physical deletion |
| H-10 | No avatar bucket or artist-image reuse for avatars |
| H-11 | UUID versioned paths with long cache lifetime; new reference uses new object URL |
| H-12 | Private local operation journal before upload and on uncertainty; never update DB reference before upload succeeds; preserve potentially orphaned objects for manual reconciliation |

Read access: authenticated audio downloads and metadata are allowed by the documented operation-aware Storage helper. Client audio signing/listing is denied by the restrictive gate; signing uses Ktor only to enforce the 1800-second contract. Public image delivery remains the Storage public URL behavior, independent of metadata SELECT policies.

An isolated Storage API legacy service-role JWT credential is required server-side for validated uploads and signing. It is not the Play History credential and must never be delivered to Android. This credential bypasses Storage RLS, which is why the Ktor Admin check and content validation are mandatory. Modern secret-key gateway behavior is not claimed tested. The separate `melody_storage_login` JDBC role has only catalog path-column writes and `users.id/role` lookup; no personal profile fields or role update.

Public image access, managed helper availability/operation dispatch, resumable service behavior and secret-key integration must be verified against an authorized live development environment before deployment. SQL compatibility fixtures and mock HTTP tests are local evidence only.

References: [Supabase resumable uploads](https://supabase.com/docs/guides/storage/uploads/resumable-uploads), [Storage access control](https://supabase.com/docs/guides/storage/security/access-control), [operation-aware helpers](https://supabase.com/docs/guides/storage/schema/helper-functions).
