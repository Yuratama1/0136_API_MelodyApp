# T-12C-R10 — Backup Provenance Evidence Reconciliation

**Project:** Melody  
**Backup:** `~/MelodyBackups/melody-development-public-20261227.dump`  
**Status:** Provenance supported by owner-provided execution evidence; not independently attested through a live database or Supabase Dashboard in this task.

## Purpose

Reconcile the provenance conclusion in T-12C-R9 with the owner-provided `pg_dump` command and terminal evidence included in the T-12C-R10 task context. T-12C-R9's statement that the available history contained no command evidence was incomplete in light of this evidence. This document records the correction without rewriting prior audit history.

## Evidence classification

### A. Owner-provided execution evidence

The owner provided this recorded command:

```sh
BACKUP_FILE="$HOME/MelodyBackups/melody-development-public-20261227.dump"

/opt/homebrew/opt/libpq@17/bin/pg_dump \
  -W \
  --format=custom \
  --schema=public \
  --file="$BACKUP_FILE" \
  "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.bjmwhpnncghptxzwlyus sslmode=require"
```

The owner also stated that the Session Pooler connection string had been obtained from Supabase Connect and had successfully connected to the same pooler host. The command records:

- Host: `aws-1-ap-southeast-1.pooler.supabase.com`
- Port: `5432`
- Database: `postgres`
- Username: `postgres.bjmwhpnncghptxzwlyus`
- Project reference present in the username: `bjmwhpnncghptxzwlyus`
- Dump scope and format: `public`, custom archive

The project reference in the username matches the known Melody project ID supplied for this task. This is owner-provided command and connection evidence supporting attribution to `melody-development`; it is not an independent live attestation. No password is recorded here. `-W` requests an interactive password prompt and does not put the password in the command shown.

### B. Owner-provided terminal evidence and local archive evidence

The owner supplied the following terminal evidence:

- File: `melody-development-public-20261227.dump`
- Size: `8,317` bytes
- SHA-256: `ffe88bdf63510f52f04497f811ba1801cd9e9ffd2731a9c4f326b0c8409df051`
- `pg_restore --list` metadata: custom format; source PostgreSQL `17.12`; dump client `17.12`; header `TOC Entries: 26`.

The file and checksum were also inspected locally during T-12C-R8, where the size and SHA-256 matched these values and `pg_restore --list` read the archive. T-12C-R10 did not re-read or modify the backup.

### C. Evidence embedded in archive metadata

The archive metadata identifies database name `postgres`, creation time `2026-12-27 19:47:49 WIB`, PostgreSQL source version `17.12`, `pg_dump` version `17.12`, custom format, and 26 total TOC entries. The archive metadata does **not** identify the pooler hostname, Supabase project name, or project ID. It therefore cannot independently prove which Supabase project produced it.

### D. Independent Dashboard or live-database verification

No live database query or independent Dashboard project-identity verification was performed for this reconciliation. A later connection, even if successful, would establish the identity of that later connection; it would not automatically prove the historical source of this archive.

## Reconciled conclusion

The owner-provided command and connection evidence support attributing the backup to the `melody-development` project reference `bjmwhpnncghptxzwlyus`. The archive metadata independently confirms database name and PostgreSQL/dump versions, but not project identity. The attribution is therefore **supported by owner-provided execution evidence, not independently attested by archive metadata or a live connection in T-12C-R10**.

Backup integrity evidence remains: size `8,317` bytes and SHA-256 `ffe88bdf63510f52f04497f811ba1801cd9e9ffd2731a9c4f326b0c8409df051`.

## Restore readiness

No restore has been performed. No safe disposable restore target has been established. Restore readiness remains **NOT VERIFIED** and is separate from source-provenance reconciliation.

## Change history

- **T-12C-R10:** Added this reconciliation to correct the incomplete provenance statement in T-12C-R9 while preserving the distinction between owner-provided evidence, archive metadata, and independent verification.
