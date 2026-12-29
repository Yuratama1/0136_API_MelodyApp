# T-13A0 — Development Database Readiness Audit Protocol

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-13A0  
**Status:** PREPARATION ONLY — NOT EXECUTED  
**Target:** Existing Supabase Cloud development project `melody-development` (`bjmwhpnncghptxzwlyus`, Singapore)  
**Repository:** `Yuratama1/0136_API_MelodyApp`  
**Governing baseline:** Locked SRS v0.1, accepted T-11B, approved D-01–D-28, accepted T-12D–T-12I

## 1. Purpose

Provide a repeatable, read-only inventory protocol before any database migration or Supabase implementation. The audit identifies current state and drift; it must not repair, create, drop, enable, disable, or otherwise modify anything.

This document is a query and evidence plan only. No query in this document has been run against Supabase.

## 2. Preconditions and Safety

Before starting:
1. Project Owner must explicitly authorize T-13A0.
2. Confirm the selected project in the Supabase dashboard is exactly `melody-development` with project ref `bjmwhpnncghptxzwlyus`.
3. Do not select or access `supabase-celeste-tree` (`tryhyhkrxozizikvixex`).
4. Use a read-only database connection/role if available. If a query requires broader privileges, stop and report the limitation; do not elevate privileges or change grants.
5. Do not retrieve Auth user records, email addresses, tokens, secrets, file contents, or personal data.
6. Record audit timestamp (UTC), project ref, connection identity/role, tool/version, and query outcomes. Redact credentials and sensitive values.
7. Run one SELECT statement at a time. Do not execute multi-statement scripts or any non-SELECT command.

## 3. Strictly Prohibited Operations

No `CREATE`, `ALTER`, `DROP`, `TRUNCATE`, `INSERT`, `UPDATE`, `DELETE`, `GRANT`, `REVOKE`, `SET ROLE`, `SET`, migration apply, Auth configuration update, Storage bucket update, upload, or object deletion.

Do not use service-role credentials in a client or paste credentials into chat. Do not expose raw Auth users, personal records, object contents, or secret configuration values.

## 4. Audit Inventory

### A. Project identity and environment

Verify in the Supabase dashboard (read-only):
- Project display name and project ref.
- Region and plan.
- PostgreSQL version.
- Current environment and dashboard URL origin.

Stop immediately if the project ref does not exactly match the approved development project.

### B. Public schema tables and columns

Run:
```sql
SELECT
  table_schema,
  table_name,
  table_type
FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY table_name;
```

Run:
```sql
SELECT
  table_name,
  ordinal_position,
  column_name,
  data_type,
  udt_name,
  is_nullable,
  column_default,
  character_maximum_length
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY table_name, ordinal_position;
```

Compare only against the approved nine-table baseline:
`users`, `songs`, `artists`, `albums`, `genres`, `playlists`, `playlist_songs`, `favorites`, `play_history`.

Expected design details are documented in T-12D. Do not infer that missing objects should be created or that unexpected objects should be deleted.

### C. Constraints and indexes

Run:
```sql
SELECT
  tc.table_name,
  tc.constraint_name,
  tc.constraint_type,
  kcu.column_name,
  ccu.table_name AS referenced_table,
  ccu.column_name AS referenced_column,
  rc.update_rule,
  rc.delete_rule
FROM information_schema.table_constraints tc
LEFT JOIN information_schema.key_column_usage kcu
  ON tc.constraint_catalog = kcu.constraint_catalog
 AND tc.constraint_schema = kcu.constraint_schema
 AND tc.constraint_name = kcu.constraint_name
 AND tc.table_name = kcu.table_name
LEFT JOIN information_schema.constraint_column_usage ccu
  ON tc.constraint_catalog = ccu.constraint_catalog
 AND tc.constraint_schema = ccu.constraint_schema
 AND tc.constraint_name = ccu.constraint_name
LEFT JOIN information_schema.referential_constraints rc
  ON tc.constraint_catalog = rc.constraint_catalog
 AND tc.constraint_schema = rc.constraint_schema
 AND tc.constraint_name = rc.constraint_name
WHERE tc.table_schema = 'public'
ORDER BY tc.table_name, tc.constraint_name, kcu.ordinal_position;
```

Run:
```sql
SELECT
  schemaname,
  tablename,
  indexname,
  indexdef
FROM pg_catalog.pg_indexes
WHERE schemaname = 'public'
ORDER BY tablename, indexname;
```

Compare PK, UNIQUE, CHECK, FK, composite FK, deletion behavior, and index definitions with T-12D/T-12E and approved decisions. Record discrepancies; do not fix them.

### D. RLS enablement and policy inventory

Run:
```sql
SELECT
  n.nspname AS schema_name,
  c.relname AS table_name,
  c.relrowsecurity AS rls_enabled,
  c.relforcerowsecurity AS force_rls
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p')
ORDER BY c.relname;
```

Run:
```sql
SELECT
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
FROM pg_catalog.pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;
```

Record current policy definitions and RLS flags. Do not test access by impersonating users or changing role/session state.

### E. Roles and grants

Run:
```sql
SELECT
  rolname,
  rolsuper,
  rolinherit,
  rolcreaterole,
  rolcreatedb,
  rolcanlogin,
  rolreplication,
  rolbypassrls
FROM pg_catalog.pg_roles
WHERE rolname NOT LIKE 'pg_%'
ORDER BY rolname;
```

Run:
```sql
SELECT
  table_schema,
  table_name,
  grantee,
  privilege_type
FROM information_schema.table_privileges
WHERE table_schema IN ('public', 'storage')
ORDER BY table_schema, table_name, grantee, privilege_type;
```

Capture only role names and privilege metadata. Do not retrieve password hashes, secrets, or connection strings. If privilege visibility is incomplete, mark it unknown.

### F. Storage inventory

Run:
```sql
SELECT
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
FROM storage.buckets
ORDER BY name;
```

Do not query object names or user file metadata. Record only bucket configuration metadata visible to the authorized read-only role. Do not upload, download, rename, or delete objects.

### G. Migration history

If the migration history relation is visible, run:
```sql
SELECT *
FROM supabase_migrations.schema_migrations
ORDER BY version;
```

If the schema/table is absent or access is denied, record that fact. Do not create the migration history table or alter migration state. Do not dump secrets or unrelated schema data.

### H. Auth configuration

Inspect the Supabase Dashboard Auth settings read-only:
- Email provider enabled/disabled.
- Email confirmation requirement.
- Password reset and email-change confirmation settings.
- Anonymous sign-in state.
- SMTP configuration presence only; never expose host credentials, passwords, API keys, or tokens.
- Redirect URL domains/origins, with sensitive query strings removed.

Do not inspect or export Auth user rows. Do not change settings.

## 5. Comparison Baseline

Compare findings against:
- T-12D: nine tables and 41-column data dictionary.
- T-12E: keys, constraints, composite FK, delete actions, index strategy.
- T-12F: Auth/profile provisioning design.
- T-12G: RLS and SQL privilege boundaries.
- T-12H: Storage access and file policy design.
- T-12I: integration/security/readiness expectations.
- Approved D-01–D-28.

The current state may legitimately be incomplete. A mismatch is an audit finding, not permission to remediate.

## 6. Required Audit Report

The Engineer must return:
1. Project identity confirmation (project ref only; no credentials).
2. Timestamp, connection role, and query execution status.
3. Table/column inventory summary.
4. Constraint/index inventory summary.
5. RLS/policy inventory summary.
6. Role/grant inventory summary.
7. Storage bucket configuration summary.
8. Migration history availability and version list.
9. Auth settings summary with secrets redacted.
10. Drift register: expected, observed, evidence, risk, recommendation.
11. Access-denied or unavailable metadata, clearly marked unknown.
12. Explicit statement confirming no writes or configuration changes were performed.

Do not include user data, raw Auth records, credentials, tokens, file contents, or Signed URLs.

## 7. Acceptance Criteria

- [ ] Exact approved project identity independently confirmed.
- [ ] All accessible read-only inventory sections completed or explicitly marked unavailable.
- [ ] Current state compared against accepted T-12D–T-12I documents and D-01–D-28.
- [ ] Every discrepancy recorded without remediation.
- [ ] No user/Auth data or secrets exposed.
- [ ] No write operation or configuration change performed.
- [ ] Evidence and limitations are reproducible.
- [ ] PM reviewed the audit report and presented findings to the Project Owner.
- [ ] Project Owner decides whether to authorize a separate migration task.

## 8. Stop Conditions

Stop without attempting a workaround if:
- Project ref differs from the approved development project.
- Available connection cannot be confirmed read-only.
- The operation asks for write permission or a non-SELECT command.
- A query exposes personal data, credentials, or secret material.
- Metadata visibility requires privilege escalation.
- Tool behavior or target environment is ambiguous.

Report the exact blocker and wait for Project Owner direction.

## 9. Authorization Boundary

This protocol does not authorize:
- Running the audit against Supabase (requires separate owner authorization and an available authorized connection).
- Any database or Storage mutation.
- Applying migrations.
- Changing Auth, RLS, SQL grants, project settings, or bucket configuration.
- Data access beyond the metadata explicitly listed above.
- Implementation of T-13A or any later task.

**Disposition:** AUDIT PROTOCOL PREPARED — NOT EXECUTED — WAITING FOR AUTHORIZED READ-ONLY CONNECTION.
