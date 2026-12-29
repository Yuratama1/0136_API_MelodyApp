# T-13A0 — Development Database Readiness Audit Report

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-13A0  
**Audit date:** 29 December 2026  
**Status:** READ-ONLY AUDIT EXECUTED — PM REVIEW REQUIRED  
**Target verified:** `melody-development` / `bjmwhpnncghptxzwlyus`  
**Database:** PostgreSQL 17.12, region `ap-southeast-1` (Singapore)  
**Repository:** `Yuratama1/0136_API_MelodyApp`  
**Baseline:** Locked SRS v0.1, accepted T-11B, approved D-01–D-28, accepted T-12D–T-12I

## 1. Executive Summary

The read-only audit connected to the approved `melody-development` Supabase project and verified its identity. The public schema is not yet at the accepted nine-table baseline: only `albums` and `songs` were found, with five columns in total. Both tables have zero rows.

**Critical security finding:** RLS is disabled on both public tables, and no policies were found in `public` or `storage`. Supabase's table inventory explicitly warns that these tables are exposed to the `anon` and `authenticated` roles through Supabase client libraries according to their table privileges. Do not use these tables from the application until RLS and appropriate policies are implemented and verified.

No remediation was applied. Enabling RLS without policies would block intended client access, so this report does not apply the suggested ALTER statements.

Other findings:
- Supabase migration history returned an empty list.
- No Storage buckets are configured.
- The composite Song–Album–Artist foreign key exists and exactly uses column-specific `ON DELETE SET NULL (album_id)`.
- The composite referenced unique key and primary keys exist.
- The Song composite FK has no covering index; Supabase linter reports one unindexed FK.
- Auth settings were not inspected through the available read-only project tools and remain unknown.
- No table rows were read or changed.

## 2. Scope, Method, and Safety

Read-only operations performed:
- Listed Supabase projects and verified the approved project reference.
- Retrieved project status and PostgreSQL version.
- Listed public tables with verbose metadata.
- Listed non-system schemas at table-metadata level.
- Listed database migration history and extensions.
- Executed SELECT-only catalog/information_schema queries for public columns, constraints, indexes, RLS flags, policies, grants, and Storage bucket metadata.
- Retrieved Supabase project issue/linter summaries.

No DDL, DML, GRANT/REVOKE, migration, Auth update, Storage mutation, or deployment was performed. No Auth user rows, credentials, secrets, or Storage object contents were retrieved.

## 3. Project Identity

| Field | Observed |
|---|---|
| Project name | `melody-development` |
| Project ref | `bjmwhpnncghptxzwlyus` |
| Region | `ap-southeast-1` (Singapore) |
| Status | `ACTIVE_HEALTHY` |
| PostgreSQL | `17.12.0.012` / engine 17 |
| Created | 26 December 2026 |

The unrelated project `supabase-celeste-tree` (`tryhyhkrxozizikvixex`) was not queried for database metadata or modified.

## 4. Public Schema Inventory

Observed public tables:

| Table | Observed columns | Rows | RLS |
|---|---:|---:|---|
| `albums` | 2 | 0 | Disabled |
| `songs` | 3 | 0 | Disabled |
| **Total** | **5** | **0** | **Both disabled** |

Observed columns:

| Table | Column | Type | Nullable | Default |
|---|---|---|---|---|
| albums | id | uuid | No | None |
| albums | artist_id | uuid | No | None |
| songs | id | uuid | No | None |
| songs | album_id | uuid | Yes | None |
| songs | artist_id | uuid | No | None |

The accepted baseline contains nine tables and 41 columns. The following seven baseline tables were not found in `public`:
- `users`
- `artists`
- `genres`
- `playlists`
- `playlist_songs`
- `favorites`
- `play_history`

The two existing tables also have incomplete column sets compared with the accepted data dictionary. In particular, required catalog fields such as album title and song title/duration/audio path are not present in the observed inventory.

The table inventory reported zero rows in both public tables. No row contents were queried.

## 5. Constraints and Indexes

Observed constraints:

| Table | Constraint | Definition |
|---|---|---|
| albums | `albums_pkey` | `PRIMARY KEY (id)` |
| albums | `albums_id_artist_id_key` | `UNIQUE (id, artist_id)` |
| songs | `songs_pkey` | `PRIMARY KEY (id)` |
| songs | `fk_songs_albums_artist` | `FOREIGN KEY (album_id, artist_id) REFERENCES albums(id, artist_id) ON DELETE SET NULL (album_id)` |

The composite FK behavior matches the approved design: deleting an Album sets only `songs.album_id` to NULL and preserves `songs.artist_id`.

Observed indexes:
- `albums_pkey`
- `albums_id_artist_id_key`
- `songs_pkey`

Supabase linter reported one unindexed foreign key: `public.songs.fk_songs_albums_artist`. This is a performance advisory, not a reason to create an index without confirming query needs and applying the approved query-driven index strategy.

## 6. RLS and Policies — Critical

| Table | RLS enabled | FORCE RLS |
|---|---:|---:|
| public.albums | No | No |
| public.songs | No | No |

No policies were returned for schemas `public` or `storage`.

Supabase classified the disabled RLS condition as **critical** and warned that `public.albums` and `public.songs` are exposed to `anon` and `authenticated` roles through Supabase client libraries according to table privileges.

**Required action:** Treat both tables as blocked from application use until a separately approved RLS implementation task provides and tests the correct policies. Do not apply `ENABLE ROW LEVEL SECURITY` alone: with no policies, client access will be denied, and the full catalog policy design has not yet been deployed.

Reference: [Supabase Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)

## 7. Grants and Privileges

The metadata query returned grants for `anon`, `authenticated`, `postgres`, and `service_role` on the two public tables. The observed grants for `anon` and `authenticated` include `REFERENCES`, `TRIGGER`, and `TRUNCATE`; no SELECT/INSERT/UPDATE/DELETE grant for those roles appeared in the returned rows.

This grant inventory is not a complete effective-permission proof. Effective access also depends on inherited role membership, schema privileges, function execution, PostgREST exposure, and other configuration. RLS-disabled exposure warning remains critical and must not be dismissed based only on this partial table-grant output.

## 8. Storage

The query of `storage.buckets` returned no bucket rows.

Therefore the three approved logical Storage categories have not been provisioned:
- Catalog Audio (private)
- Album Artwork (public)
- Artist Images (public)

No bucket or object was created, read, or modified.

## 9. Migration History and Extensions

Supabase migration history returned an empty list.

The extension inventory included installed `pgcrypto` (1.3), `uuid-ossp` (1.1), and `pg_stat_statements` (1.11), among others. This is inventory only; no extension was enabled or modified during the audit.

An empty migration list indicates that the Supabase migration-history API currently reports no migrations. It does not independently prove that no manual SQL changes have ever been made; observed tables and constraints demonstrate existing database objects.

## 10. Auth Configuration — Dashboard Evidence Review (29 December 2026)

A read-only manual review was completed from Project Owner-provided screenshots of the Supabase Dashboard for the verified `melody-development` project. No settings were changed.

### 10.1 Sign-in / Providers

| Setting | Observed state | Assessment |
|---|---|---|
| Allow new users to sign up | ON | Consistent with public user registration |
| Allow manual linking | OFF | No current Melody requirement identified |
| Allow anonymous sign-ins | OFF | Matches D-10 |
| Confirm email | ON | Matches D-10 |
| Email provider | Enabled | Required provider is available |
| Other visible OAuth providers | Disabled | No additional provider is required by the current scope |

The additional Dashboard screenshots show the Email Templates overview and Security notification toggles. The Email Templates page states that custom SMTP must be configured before templates can be edited; individual template content therefore remains unreviewed. The available screenshot does not expose the Auth service field `mailer_secure_email_change_enabled`, so secure email-change configuration remains **NOT VERIFIED**. Password recovery is an email action/template and application redirect flow, not a standalone confirmation toggle equivalent to signup confirmation; the Recovery template and recovery redirect flow still need an end-to-end check.

### 10.2 URL Configuration

| Setting | Observed state | Assessment |
|---|---|---|
| Site URL | `http://localhost:3000` | Development placeholder; not yet validated for Melody Android auth flows |
| Redirect URLs | Empty | Callback/deep-link allowlist has not been configured |

The exact Android callback URI and any development/production redirect origins must be defined from the approved Android authentication flow before configuration. Do not invent or add a URI based on assumption. The current empty allowlist is a readiness gap for redirect-based confirmation/recovery flows.

### 10.3 SMTP

| Setting | Observed state | Assessment |
|---|---|---|
| Enable custom SMTP | OFF | Does not match D-10 |

D-10 requires custom SMTP from the start. The Email Templates overview confirms templates are currently locked behind custom SMTP setup. No provider, sender identity, or SMTP credential values were visible or collected. Credentials must not be shared in screenshots or chat.

### 10.4 Security Notification Toggles

The Security section screenshot shows all visible notification toggles OFF: Password changed, Email address changed, Phone number changed, Sign-in method linked/removed, and MFA method added/removed. These are security notification emails, not the signup email-confirmation requirement or the secure email-change confirmation setting. Their OFF state is recorded as an observation; D-10 does not explicitly require these notifications, so do not change them without a separate product/security decision.


### 10.6 SMTP Provider Candidate — Resend (Owner-approved candidate, not configured)

The Project Owner agreed to proceed with **Resend as the SMTP provider candidate** for Melody. This is a provider selection for evaluation/planning only; it is not authorization to create an account, verify a domain, generate credentials, or change Supabase Auth settings.

Current public Resend information reviewed on 29 December 2026:
- Free transactional tier: 3,000 emails/month, capped at 100 emails/day, with up to 3 verified domains.
- SMTP relay is supported; Supabase lists Resend as a compatible custom SMTP provider and offers a guided partner integration.
- Sending from a Melody-owned sender domain requires domain verification and appropriate DNS authentication records. The sender domain and sender address have not been selected.
- Supabase's built-in SMTP is restricted to pre-authorized team addresses and currently has a 2 emails/hour limit; it is intended for non-production testing, not general user delivery.

Planning requirements before setup:
1. Owner chooses/controls a domain or approved sending subdomain and sender address.
2. Verify Resend account/domain requirements and publish the provider's DNS records (SPF/DKIM; assess DMARC policy).
3. Generate an SMTP/API credential in Resend and enter it only in Supabase Dashboard's protected SMTP form; never commit it to GitHub or share it in chat.
4. Configure SMTP host/port/username and sender identity using Resend's current official values at setup time.
5. Enable Supabase Custom SMTP only after the owner reviews the sender/domain and confirms the action.
6. Test signup confirmation, recovery, and email-change flows with controlled test accounts; verify delivery, redirects, and secure email-change behavior.

**Status: PROVIDER CANDIDATE APPROVED; ACCOUNT/DOMAIN/SMTP CONFIGURATION NOT STARTED.** Owner subsequently directed that no domain be used. Resend is therefore limited to owner-inbox testing unless a verified domain is later supplied. No account was created, no DNS changed, no credentials generated, and no Supabase setting changed.


### 10.7 Verified Resend SMTP Connection Parameters

Official Resend SMTP documentation was checked on 29 December 2026:
- SMTP host: `smtp.resend.com`
- Recommended secure port: `465` (SMTPS). Resend also documents STARTTLS ports `587` and `2587`.
- SMTP username: `resend`
- SMTP password: a Resend API key (create a dedicated key for this integration; never commit or paste it into chat).
- Sender address: must use a verified sending domain; `onboarding@resend.dev` is a Resend-provided testing sender and is not the planned Melody production identity.

Resend Free quota confirmed in its official quota documentation: 3,000 transactional emails/month, 100/day, and up to 3 verified domains. Sent and received email count toward the quota. A quota-exceeded send is rejected with HTTP 429 and is not automatically queued for later delivery.

Supabase's current SMTP documentation states the built-in SMTP is restricted to team-authorized recipient addresses and 2 emails/hour; custom SMTP works on the Free plan. Enabling custom SMTP through Dashboard changes the email rate limit to 30 messages/hour (this is a separate Supabase Auth rate limit from Resend's own quota).

Sources:
- Resend SMTP: https://resend.com/changelog/smtp-service
- Resend quotas: https://resend.com/docs/knowledge-base/account-quotas-and-limits
- Supabase custom SMTP: https://supabase.com/docs/guides/auth/auth-smtp

These values are recorded for planning only. Do not configure until the owner supplies/approves a verified sending domain and sender address. No credentials or provider settings have been changed.


### 10.8 Owner Direction — No Custom Domain Available (29 December 2026)

The Project Owner stated that Melody currently has no owned domain and does not want to acquire/use a domain for this setup. This is recorded as an operational constraint and direction; it does **not** silently amend the previously approved D-10 requirement for custom SMTP from the start.

Impact:
- Resend's shared test sender `onboarding@resend.dev` is restricted to sending test emails to the email address associated with the Resend account. It cannot deliver Melody authentication emails to arbitrary users without a verified sender domain.
- Therefore, Resend without a verified domain is suitable only for a narrow owner-inbox smoke test, not for validating real signup/recovery/email-change delivery to Melody users.
- Supabase's built-in SMTP can be used for limited development testing, but Supabase documents it as restricted to team-authorized recipient addresses and a low sending rate; it is not a production/general-user delivery solution.
- No domain purchase, DNS change, Resend account setup, API key creation, or Supabase Auth setting change is authorized or performed.

Decision needed before treating Auth SMTP readiness as resolved:
1. Keep D-10 unchanged and defer user-facing Auth email testing/configuration until a verified sender domain is available; or
2. Explicitly approve a documented scope change to defer the custom-SMTP-from-start requirement for the current development milestone, accepting the built-in SMTP limitations.

Until that decision is made, custom SMTP readiness remains **BLOCKED / NOT CONFIGURED**. The existing D-10 baseline remains in force.

### 10.5 Auth Review Conclusion

**Partially audited — configuration gaps confirmed.** Email provider, signup, email confirmation, and anonymous sign-in match the baseline. Custom SMTP is disabled, redirect URLs are empty, and the Site URL remains localhost. The secure email-change setting (`mailer_secure_email_change_enabled`) is unverified. Password recovery's Recovery email/template and redirect flow have not yet been tested; it should not be described as a separate confirmation toggle. Security notification toggles shown in the Dashboard are all OFF; these are distinct from authentication confirmations and are not mandated by D-10.

No Auth, URL, or SMTP setting was modified. T-13B implementation must remain blocked until the owner approves the exact redirect/callback design and SMTP provider setup, and the remaining email-flow settings are verified.

## 11. Supabase Issue/Linter Results

The project issue query reported:
- Security check: complete, no issues returned by the issue endpoint.
- Performance check: complete, one info-level issue — unindexed FK on `public.songs`.
- Health check: complete, no issue returned in the response.

The security issue endpoint's empty list does not override the explicit critical RLS-disabled advisory returned by table inventory. The RLS advisory is retained as a critical finding in this report.

## 12. Drift and Risk Register

| ID | Finding | Risk | PM recommendation |
|---|---|---|---|
| A0-01 | Only 2 of 9 public baseline tables exist | Critical functional/schema gap | Plan baseline migration after owner approval |
| A0-02 | Only 5 of 41 expected columns observed | Critical functional/schema gap | Reconcile exact data dictionary before migration |
| A0-03 | RLS disabled on albums and songs | Critical security risk | Block app use; prepare RLS implementation with complete policies and negative tests |
| A0-04 | No public/storage policies returned | High security/configuration gap | Implement only under T-13C/T-13D approved task |
| A0-05 | No Storage buckets configured | High feature readiness gap | Resolve bucket names and setup under T-13D |
| A0-06 | Migration history empty | High migration governance gap | Establish versioned migration baseline only after review |
| A0-07 | Composite FK lacks covering index | Low performance advisory | Evaluate against query-driven strategy; do not add blindly |
| A0-08 | Auth partially audited: custom SMTP OFF, redirect allowlist empty, Site URL localhost; password-reset/email-change confirmation unverified | High Auth readiness gap | Define approved Android callback URLs, configure SMTP under owner authorization, and verify remaining email-flow settings before T-13B |
| A0-09 | Existing objects have no defaults on observed ID columns | Design mismatch / migration concern | Reconcile with D-02/D-18 before migration |
| A0-10 | Table grants include broad non-DML privileges for client roles | Security-hardening concern | Inspect effective privileges and define minimum grants in T-13C |

## 13. Acceptance Criteria Status

- [x] Exact approved project identity independently confirmed.
- [x] Accessible public table/column inventory completed.
- [x] Constraint/index inventory completed.
- [x] RLS and policy inventory completed for public/storage.
- [x] Grants metadata inventory completed.
- [x] Storage bucket inventory completed.
- [x] Migration history availability checked.
- [x] Dashboard screenshots reviewed for signup, Email provider, email confirmation, anonymous sign-in, Site URL, redirect allowlist, and custom SMTP toggle.
- [ ] Secure email-change setting (`mailer_secure_email_change_enabled`) verified.
- [ ] Recovery email/template and password-reset redirect flow verified end-to-end (templates currently locked until custom SMTP setup).
- [x] Security notification toggle states recorded as OFF; no changes made.
- [ ] Exact Android callback/deep-link URI and redirect origins approved.
- [x] Findings compared with accepted baseline and recorded.
- [x] No Auth user data or secrets exposed.
- [x] No write operation or configuration change performed.
- [ ] PM final review and Project Owner acceptance of audit findings pending.

## 14. Recommended Next Steps

1. Keep current database unchanged while the audit report is reviewed.
2. Review and merge the T-13A0 protocol/report documentation PRs if accepted by the Project Owner.
3. Verify the secure email-change setting, inspect the Recovery and Change email address templates, and define the password-recovery redirect flow; obtain owner approval for exact Android callback/deep-link URIs and redirect origins.
4. Prepare the custom SMTP configuration plan; do not enable it or enter credentials until provider/sender details and owner authorization are available.
5. Prepare a bounded T-13A schema-baseline migration task with exact table/column/constraint definitions, migration ordering, tests, and rollback/forward-fix plan.
6. Prepare a separate T-13C RLS/privilege task. Do not enable RLS without the complete approved policies and access tests.
7. Prepare T-13D Storage task after bucket names and lifecycle decisions are resolved.
8. Obtain explicit Project Owner approval for each implementation task before applying any migration or configuration.

## 15. Authorization Boundary and Audit Conclusion

This audit was read-only. It does not authorize:
- Applying migrations or changing database schema.
- Enabling RLS or changing policies/grants.
- Creating Storage buckets or uploading objects.
- Changing Auth/SMTP/project settings.
- Inserting, updating, or deleting data.
- Deploying or modifying Android source code.

**Conclusion:** The approved Supabase project is reachable and its current database is an incomplete scaffold, not the accepted Melody backend baseline. The most urgent blocker is disabled RLS on both existing public tables. Database baseline migration, RLS, Storage, and Auth work must be planned as separate bounded tasks and authorized before implementation.
