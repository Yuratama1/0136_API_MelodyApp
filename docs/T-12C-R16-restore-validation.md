# T-12C-R16 — PostgreSQL 17 Runtime Verification & Restore Validation

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Repository:** `0136_API_MelodyApp`  
**Task:** T-12C-R16  
**Validation date:** 29 December 2026  
**Status:** Restore test executed; evidence documented for PM review.

## 1. Objective

Verify that the PostgreSQL 17.12 local environment can restore the available public-schema backup (including table-data sections, which were found to contain zero rows) from the Supabase development database into a disposable local database using a non-superuser restore account.

This test validates restoration of the objects and contents actually present in the archive. It does not establish that a full Supabase project backup can be restored.

## 2. Source backup and scope

| Attribute | Observed value |
|---|---|
| Archive file | `melody-development-public-20261227.dump` |
| Archive format | CUSTOM |
| Compression | gzip |
| Archive TOC entries | 26 |
| Source PostgreSQL version | 17.12 |
| pg_dump version | 17.12 |
| Archive creation time | 2026-12-27 19:47:49 WIB |
| Scope | `public` schema only |

The archive TOC contained two tables (`albums`, `songs`), their table-data entries, constraints, schema metadata, ACL entries, and default ACL entries.

**Archive integrity:** SHA-256 recorded before restore: `ffe88bdf63510f52f04497f811ba1801cd9e9ffd2731a9c4f326b0c8409df051`. The same SHA-256 was recalculated after the restore test on 2026-12-29, confirming the archive file remained byte-for-byte unchanged.

**Scope limitation:** this archive is not a full Supabase backup. It does not represent Supabase Auth, Storage configuration or file bytes, project settings, or other schemas/services not included in the public-schema dump.

## 3. Local test environment

| Component | Verified configuration |
|---|---|
| PostgreSQL server | 17.12 (Homebrew), arm64 |
| Connection | `127.0.0.1:5433` |
| Database | `melody_restore_test` |
| Database owner | `melody_restore_owner` |
| Login role | `melody_restore_user` |

The disposable database was created with UTF8 encoding and `melody_restore_owner` as its owner.

### 3.1 Role separation

Two local roles were created:

- `melody_restore_owner`: NOLOGIN, NOSUPERUSER, NOCREATEDB, NOCREATEROLE.
- `melody_restore_user`: LOGIN, NOSUPERUSER, NOCREATEDB, NOCREATEROLE, NOINHERIT.

Membership was granted from `melody_restore_user` to `melody_restore_owner`. Verification showed:

| Check | Observed result |
|---|---|
| Restore user is a member of owner role | true |
| Restore user inherits owner privileges | false |
| Restore user is superuser | false |
| Restore user can create in `public` before SET ROLE | false |
| Restore user can create in `public` after SET ROLE to owner | true |

This verifies that the login role does not automatically inherit owner privileges and can explicitly assume the owner role for the restore operation.

## 4. Restore procedure and issue handling

### 4.1 Initial preflight

The local server was verified as PostgreSQL 17.12. SCRAM-authenticated login succeeded. The target database was confirmed to have no tables in schema `public` before restoration.

### 4.2 Existing public schema

The first authenticated restore attempt stopped because PostgreSQL had already created schema `public` in the new database:

```text
ERROR: schema "public" already exists
Command was: CREATE SCHEMA public;
```

No table creation or data restoration was reported in that failed attempt.

### 4.3 Selective restore list

A separate restore list was generated from the archive TOC. It excluded:
- Creation of schema `public`, because that schema already existed.
- Schema COMMENT and ACL entries.
- Table ACL entries.
- Default ACL entries.

The resulting list selected eight entries:
1. Table `albums`.
2. Table `songs`.
3. Data for `albums`.
4. Data for `songs`.
5. Unique constraint `albums_id_artist_id_key`.
6. Primary key `albums_pkey`.
7. Primary key `songs_pkey`.
8. Foreign key `fk_songs_albums_artist`.

The original archive was not modified.

### 4.4 Restore command

The restore was run with the non-superuser login and explicit owner role. The command used `--no-owner`, `--no-acl`, and `--exit-on-error`. It did not use `--clean` or `--create`.

The restore output reported creation of both tables, processing of both table-data entries, and creation of all four constraints. The command returned to the shell prompt without a reported restore error.

## 5. Post-restore verification

### 5.1 Tables and ownership

The database query returned:

| Schema | Table | Owner |
|---|---|---|
| public | albums | melody_restore_owner |
| public | songs | melody_restore_owner |

### 5.2 Record counts

| Table | Restored record count |
|---|---:|
| albums | 0 |
| songs | 0 |

### 5.3 Constraints

The database returned four constraints:

| Table | Constraint | Type | Definition |
|---|---|---|---|
| albums | albums_id_artist_id_key | UNIQUE | UNIQUE (id, artist_id) |
| albums | albums_pkey | PRIMARY KEY | PRIMARY KEY (id) |
| songs | songs_pkey | PRIMARY KEY | PRIMARY KEY (id) |
| songs | fk_songs_albums_artist | FOREIGN KEY | FOREIGN KEY (album_id, artist_id) REFERENCES albums(id, artist_id) ON DELETE SET NULL (album_id) |

### 5.4 Source archive data verification

The archive was independently inspected using `pg_restore --data-only` for each table. The emitted COPY sections were:

```sql
COPY public.albums (id, artist_id) FROM stdin;
\.
```

```sql
COPY public.songs (id, album_id, artist_id) FROM stdin;
\.
```

There were no data rows between the COPY header and the COPY terminator for either table. Therefore, the source archive itself contains zero records for both tables.

The restored counts (zero) match the source archive. The empty target tables are not evidence of records being lost during this restore; the archive contains no records to restore.

## 6. Acceptance criteria assessment

| Criterion | Evidence | Result |
|---|---|---|
| PostgreSQL 17.12 local runtime available | Version and connection query | PASS |
| Restore account is non-superuser | Role query | PASS |
| Owner role is separated from login role | Membership and privilege checks | PASS |
| Target `public` schema had no tables before restore | Pre-restore `public` table query | PASS |
| Tables are restored | Post-restore `pg_tables` query | PASS |
| Table ownership is assigned to restore owner | `pg_tables.tableowner` query | PASS |
| Constraints and composite foreign key are restored | `pg_constraint` query | PASS |
| Restored data matches source archive contents | Archive COPY inspection and row counts | PASS — both source tables contain zero rows |
| Original archive remains unchanged | Restore was read-only against the archive; separate restore-list file used | PASS |

## 7. Limitations

- This test validates a public-schema CUSTOM archive, not a full Supabase project backup.
- Both source tables were empty. Restoration of non-empty table data has not been demonstrated by this test.
- A successful restore of this archive does not validate recovery of Auth users, Storage objects, project settings, secrets, or other Supabase-managed services.
- The initial schema-exists error was resolved by excluding the schema creation entry from the restore list; no destructive clean/recreate operation was used.

## 8. PM conclusion

The local PostgreSQL 17.12 restore test successfully reconstructed the two tables and four constraints contained in the selected archive entries. Ownership was assigned to `melody_restore_owner`. The zero-row result is consistent with the source archive, which was independently shown to contain no rows for either table.

**R16 is submitted for PM review with the above scope limitation:** non-empty data restoration remains untested. This report does not authorize remote restore, production changes, or any change to the locked SRS.

---
