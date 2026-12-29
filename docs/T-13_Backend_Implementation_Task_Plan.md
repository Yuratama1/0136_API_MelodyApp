# T-13 — Backend Implementation Task Plan

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** PLANNING ONLY — NOT AUTHORIZED FOR IMPLEMENTATION  
**Owner decision:** T-12D through T-12I accepted as design documentation on 29 December 2026  
**Governing baseline:** Locked SRS Melody v0.1, accepted T-11B, approved T-11E decisions, accepted T-12D–T-12I  
**Repository:** `Yuratama1/0136_API_MelodyApp`

## 1. Purpose

Convert the accepted backend design documents into bounded Engineer tasks with dependencies, scope, acceptance criteria, and verification evidence. This plan does not authorize code changes, SQL execution, migration application, Supabase changes, deployment, or merging any pull request.

## 2. Governance and Preconditions

1. SRS Melody v0.1 remains locked and unchanged.
2. T-11B remains the accepted nine-table baseline.
3. T-12D–T-12I are accepted by the Project Owner as design documents; their documented TBDs remain open.
4. Documentation PRs #2–#8 remain separate GitHub changes. Their merge is not implied by design acceptance and requires explicit Project Owner approval.
5. Before implementation starts, the relevant accepted design documents must be available on the implementation base branch. The owner must authorize the specific task and its target environment.
6. Supabase changes are limited to the existing `melody-development` project only, after explicit authorization. Never touch `supabase-celeste-tree`.
7. Use versioned Supabase CLI migrations. No local Supabase Stack/Docker and no pgAdmin in the initial workflow.
8. Never put service-role secrets, credentials, tokens, or Signed URLs in source control or Android.
9. Engineer must provide commit/PR, exact diff, test output, and verification evidence. PM reviews against acceptance criteria; Project Owner decides final acceptance.

## 3. Proposed Task Sequence

| Task | Name | Scope | Dependency / gate |
|---|---|---|---|
| T-13A0 | Development Database Readiness Audit | Read-only inventory of current schema, extensions, roles/grants, existing policies, Storage buckets, Auth settings, and migration history in the authorized development project. No changes. | Owner authorization for read-only audit; before any migration |
| T-13A | Database Baseline Migration | Prepare versioned migration(s) for the nine approved tables, defaults, PK/UNIQUE/CHECK/FK, composite FK, deletion actions, and baseline indexes. Test in disposable/local PostgreSQL-compatible environment before applying to cloud. | T-13A0 reviewed; T-12D/T-12E available on base branch; separate owner implementation approval |
| T-13B | Auth and Profile Provisioning | Finalize D-16 validation details and metadata key; implement trusted profile provisioning, role=user default, safe function privileges, and failure/rollback tests. | T-12F accepted; C-01–C-04 resolved; schema task accepted; separate owner approval |
| T-13C | RLS and SQL Privileges | Implement Admin role checking without recursion, owner-scoped policies, profile column protection, minimum grants, and negative access tests. | T-12G accepted; C-05–C-08 resolved or explicitly scoped out; Auth task accepted; separate owner approval |
| T-13D | Storage Setup and Policies | Finalize bucket names/path/limits, private/public access, Admin writes, signed URL behavior, file validation enforcement, and lifecycle. | T-12H accepted; C-09–C-14 resolved; separate owner approval |
| T-13E | Android–Backend Contracts | Document and implement only approved per-feature REST/PostgREST/Auth/Storage contracts in existing Android architecture; no unapproved endpoint or service. | T-12I accepted; C-18 resolved per feature; Android repo task and owner approval |
| T-13F | Play History Enforcement | Implement trusted D-13 playback-session accounting, threshold and anti-seek behavior, at-most-one record/session, and negative tests. | C-08 resolved; Android playback integration and RLS accepted; separate owner approval |
| T-13G | MusicBrainz Integration | Implement approved centralized ≥1.1-second rate limit, queue, User-Agent, 503 backoff+jitter, and cache. No Edge Function assumption without approval. | C-15 resolved; architecture decision and owner approval |
| T-13H | Recovery and Performance Verification | Define and run approved non-empty restore test, recovery scope, D-14 benchmark protocol and evidence. Do not claim full Supabase recovery unless all relevant services are covered. | C-16/C-17 resolved; safe test dataset and environment approval |

Tasks may be split further into smaller implementation PRs after the relevant design decisions and scope are approved. No task may silently add schema, feature, endpoint, or architecture changes.

## 4. Recommended First Task: T-13A0 Readiness Audit

The first operational task should be a read-only audit, not a schema migration.

### Scope

- Confirm project identity is exactly `melody-development` / `bjmwhpnncghptxzwlyus`.
- Inventory current public schema tables, columns, constraints, indexes, and migration history.
- Inventory existing RLS enablement and policies without changing them.
- Inventory database roles/grants relevant to the planned migration and Auth/RLS.
- Inventory Storage bucket names and access settings without creating or modifying buckets.
- Inspect Auth settings relevant to D-10 without changing configuration.
- Record current project/branch baseline and backup/recovery limitations.

### Out of scope

- No CREATE/ALTER/DROP/TRUNCATE.
- No migration application.
- No policy or grant changes.
- No Auth or SMTP changes.
- No Storage bucket or object changes.
- No test data insertion/deletion.
- No deployment or project creation.

### Acceptance criteria

- [ ] Correct project identity independently verified.
- [ ] Read-only inventory captured with timestamps and redaction of secrets/personal data.
- [ ] Existing objects/policies are compared with the accepted nine-table baseline.
- [ ] Drift, missing objects, unexpected objects, and blockers are listed without correcting them.
- [ ] No database, Auth, Storage, or project setting was modified.
- [ ] PM review completed and Project Owner receives findings before any implementation task.

## 5. Implementation Definition of Done

Every implementation task must provide:

1. Approved task ID, scope, target repository/project, and preconditions.
2. Branch and pull request; no direct unreviewed changes to main.
3. Exact files/migrations/configuration changed.
4. Tests covering valid and invalid cases, including authorization-denied cases where relevant.
5. Migration precondition/postcondition and verification queries when applicable.
6. Backup/recovery and forward-fix plan proportionate to risk.
7. Commit SHA and GitHub diff.
8. Evidence from the actual authorized environment for changes that reach Supabase.
9. Explicit list of known limitations and uncompleted criteria.
10. PM review and Project Owner acceptance before marking task complete.

## 6. Open Decisions Carried Forward

The following remain open and must be resolved only when their dependent task is prepared:

- C-01–C-04: Auth metadata key, display-name edge rules, function privilege/search_path, retry and error behavior.
- C-05–C-08: Admin helper, role column protection, FORCE RLS/minimum grants, trusted Play History D-13 enforcement.
- C-09–C-14: Storage bucket names, object paths, Signed URL expiry/refresh, file validation, byte limits, lifecycle/orphans, avatar mapping.
- C-15: MusicBrainz rate-limit mechanism, cache TTL, retry limit.
- C-16: Benchmark dataset/endpoints/duration/tooling/environment.
- C-17: Non-empty restore and broader recovery coverage.
- C-18: Per-feature Android–Supabase contracts.
- C-19: Admin bootstrap and operational secret-handling runbook.

Acceptance of T-12D–T-12I does not mean these TBDs have been resolved.

## 7. Authorization Boundary

This plan does not authorize:
- Merging PR #2–#8.
- Running a read-only audit against Supabase.
- Creating or applying migrations.
- Modifying schema, constraints, indexes, RLS, SQL privileges, Auth, Storage, or project settings.
- Changing Android source code.
- Inserting, updating, or deleting data or Storage objects.
- Deploying or creating another Supabase project.

The Project Owner must approve the specific next task and its environment before work begins.

## 8. PM Recommendation

Proceed in this order:
1. Obtain separate approval to merge the accepted documentation PRs #2–#8, if the Owner wants them incorporated into `main`.
2. Obtain explicit authorization for T-13A0 read-only audit.
3. Review audit findings and reconcile any existing schema drift.
4. Prepare T-13A migration task only after the audit and owner approval.
5. Continue to Auth, RLS, Storage, and integration in dependency order.

**PM disposition:** TASK PLAN READY FOR PROJECT OWNER REVIEW. NO IMPLEMENTATION AUTHORIZED.
