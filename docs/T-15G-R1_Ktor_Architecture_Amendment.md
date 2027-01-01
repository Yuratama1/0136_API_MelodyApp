
# T-15G-R1 — Ktor Architecture Amendment

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Amendment:** Ktor Supporting Service for MusicBrainz  
**Revision:** R2 — Documentation Reconciliation  
**Baseline:** Melody SRS v0.1 (LOCKED)  
**Related Decisions:** D-11, D-20-R1, D-24, D-25, D-26, D-28  
**Status:** PROPOSAL — PENDING FORMAL APPROVAL

---

## 1. Purpose

Dokumen ini mengajukan penyesuaian arsitektur teknis
untuk mendukung integrasi MusicBrainz melalui layanan
backend Kotlin Ktor.

Tujuannya adalah menyediakan mekanisme terpusat untuk:

- MusicBrainz API communication.
- Request validation.
- Queue coordination.
- Rate limiting.
- Cache.
- Retry.
- Error handling.
- Admin authorization.

Ktor diusulkan sebagai supporting service dan tidak
dimaksudkan untuk menggantikan platform Supabase
yang telah menjadi baseline backend Melody.

## 2. Baseline and Authority

Dokumen ini tunduk pada:

1. Melody SRS v0.1 (LOCKED).
2. T-11B Backend Database Design.
3. T-11E Backend Technical Decision Register.
4. D-11 MusicBrainz Rate Limiting.
5. D-20-R1 Supabase Free Development Workflow.
6. D-24 Development Tooling.
7. D-25 Migration Management.
8. D-26 Rollback Strategy.
9. D-28 Database Administration Interface.

Dokumen ini tidak memiliki kewenangan untuk mengubah
keputusan tersebut secara sepihak.

## 3. Background

Rancangan awal T-15G menggunakan mekanisme integrasi
MusicBrainz berbasis Supabase Edge Functions dan
queue infrastructure.

Project Owner kemudian menyetujui penggunaan
lingkungan pengembangan berikut:

- Supabase Cloud `melody-development`.
- Supabase Free Plan.
- Supabase Dashboard.
- Supabase CLI untuk versioned migrations.
- Tanpa Docker dan tanpa Supabase Local Stack
  dalam workflow awal.

Pengembangan Ktor diusulkan sebagai supporting service
agar integrasi MusicBrainz dapat dikerjakan menggunakan
Kotlin dan Visual Studio Code.

Proposal ini tidak membatalkan keputusan workflow
yang telah disetujui.

## 4. Proposed Architecture Decision

### 4.1 Ktor Supporting Service

Technology:

- Language: Kotlin.
- Framework: Ktor.
- HTTP Server: Ktor Server.
- HTTP Client: Ktor Client.
- Serialization: Kotlin serialization atau mekanisme
  lain yang disetujui setelah dependency review.
- Development IDE: Visual Studio Code.

Exact Kotlin, JDK, Ktor, and dependency versions
must be selected and recorded during project foundation.

Ktor is responsible only for the approved supporting
MusicBrainz integration scope.

### 4.2 Supabase

Supabase remains the designated primary backend
platform.

Responsibilities:

- Authentication.
- User session management.
- JWT issuance and refresh.
- PostgreSQL database.
- RLS.
- Storage.
- Existing catalog data management.

Primary development project:

`melody-development`

Plan:

Supabase Free Plan.

Database administration interface:

Supabase Dashboard.

No new Supabase project or Supabase Branching is
introduced by this proposal.

### 4.3 Android

Android remains based on:

- Kotlin.
- Jetpack Compose.
- MVVM.
- Existing repository and data layers.
- Existing audio playback requirement.

Android must not connect directly to PostgreSQL using
database credentials.

Android must not contain privileged Supabase secrets.

MusicBrainz candidate metadata must be reviewed by
Admin before being passed to the existing catalog
management process.

## 5. Proposed High-Level Architecture

```text
+--------------------------------------+
|           Melody Android             |
|                                      |
| Kotlin + Jetpack Compose + MVVM      |
|                                      |
| Catalog / Admin / Music Player       |
+------------------+-------------------+
                   |
             REST API / HTTPS
                   |
        +----------+-----------+
        |                      |
+-------v---------+   +--------v---------+
| Supabase        |   | Ktor Supporting  |
|                 |   | Service          |
| Auth            |   |                  |
| PostgreSQL      |   | MusicBrainz API  |
| RLS             |   | Queue            |
| Storage         |   | Rate Limiter     |
|                 |   | Cache            |
+-----------------+   | Retry Handler    |
                      +--------+---------+
                               |
                      +--------v---------+
                      | MusicBrainz API  |
                      |                  |
                      | Artist           |
                      | Release          |
                      | Recording        |
                      +------------------+
```

This diagram describes the proposed responsibility
boundary, not a deployed or verified system.

## 6. Database Strategy

### 6.1 Primary Database

Supabase Cloud project `melody-development`
remains the designated development database environment.

The approved nine business tables remain unchanged.

No table, column, foreign key, RLS policy, or deletion
policy may be altered without a separately approved
change.

### 6.2 Local PostgreSQL

Local PostgreSQL may be used for isolated testing.

Database `melody_test` is not the primary Melody
development database.

Tests executed against local PostgreSQL do not prove
that the same behavior works against Supabase Cloud.

### 6.3 Database Administration

D-28 specifies Supabase Dashboard as the administration
interface in the initial workflow.

pgAdmin is not used as the approved initial workflow
for the primary Supabase development database.

### 6.4 Migration Management

D-25 remains applicable:

- SQL migrations are versioned.
- Supabase CLI is used for migration management.
- Migration source is tracked in Git.
- Migration must be reviewed before application.
- Remote changes require a separate task and
  Project Owner authorization.
- Applied migrations must not be edited casually.
- Future changes use new migrations.

This amendment does not authorize running migrations.

## 7. Authentication and Authorization

### 7.1 Supabase JWT

Ktor must not trust an identity supplied only through
request body or client headers.

The proposed integration must validate a Supabase-issued
JWT using a trusted server-side verification method.

Validation must cover:

- signature;
- issuer;
- audience;
- expiration;
- token validity.

The exact JWT verification mechanism must be selected
after inspecting the current Supabase project
configuration.

### 7.2 Admin Authorization

Admin role must come from an authoritative trusted
source.

A client-provided `role=admin` is never sufficient.

The exact role verification mechanism remains pending
technical review and formal approval.

### 7.3 Secret Management

- No PostgreSQL credential in APK.
- No Service Role Key in APK.
- No private signing key in source control.
- No hardcoded backend secret.
- Server-side secrets must be provided through an
  approved environment configuration mechanism.

The Service Role Key must never be exposed to
untrusted clients.

### 7.4 Acceptance Limitation

Mock JWT or mock Admin authorization can be used
for isolated unit testing.

Mock tests do not prove actual Supabase authentication
integration.

Production authorization must remain unaccepted
until actual trusted verification is demonstrated.

## 8. MusicBrainz Integration Architecture

Ktor is proposed to provide:

1. Artist search.
2. Release search.
3. Recording search.
4. MBID lookup.
5. Request validation.
6. JSON mapping.
7. Error normalization.
8. Cache access.
9. Retry management.
10. Queue coordination.

External metadata remains candidate data.

Admin approval is required before catalog insertion.

## 9. Queue and Rate Limiting

Reference: D-11.

Minimum interval:

1,100 milliseconds between consecutive upstream
MusicBrainz requests.

### 9.1 Required Behavior

- All upstream requests use one approved coordinator.
- Concurrent callers must not bypass the coordinator.
- Cache hits must not generate upstream requests.
- Retry requests use the same coordinator.
- Queue failures must be observable.

### 9.2 Single-Instance Limitation

A single Ktor process can coordinate requests handled
by that process.

It does not automatically coordinate multiple Ktor
instances or separate hosts.

### 9.3 Durability

An in-memory queue is not durable.

Process restart may lose queued work.

The queue persistence and recovery strategy must be
selected and tested before acceptance.

### 9.4 Multi-Instance Coordination

A shared coordination mechanism is required if multiple
backend instances can send requests concurrently.

Its implementation must be approved and tested.

No local single-instance test may be used to claim
global multi-instance coordination.

## 10. Cache Architecture

Required TTL:

24 hours.

Cache requirements:

- key includes entity type;
- key includes normalized query or MBID;
- cache expiration is enforced;
- cache hit avoids upstream requests;
- failed upstream results are not stored as valid
  metadata.

Cache storage mechanism remains pending review.

An in-memory cache is acceptable only if its lifecycle
and restart limitations are explicitly documented.

Persistent cache requires an approved storage strategy.

No unapproved database migration is authorized by
this amendment.

## 11. Retry Architecture

HTTP 503 must use exponential backoff and jitter.

HTTP 429 must respect a valid Retry-After header
when supplied by MusicBrainz.

Requirements:

- bounded retries;
- exponential delay;
- jitter;
- rate limiter coordination;
- retry outcome logging;
- terminal error handling.

Exact parameters must be proposed and approved
before implementation acceptance.

## 12. User-Agent

Every upstream MusicBrainz request must include:

`Melody/{version} ({contact})`

The final contact must be controlled by the project
owner or project team.

A placeholder address must not be used as the
production identity.

## 13. Local Development Workflow

### 13.1 Backend

- Develop Ktor in Visual Studio Code.
- Run Ktor locally during development.
- Keep dependency versions documented.
- Keep secrets outside source control.
- Do not deploy Ktor to Cloud without approval.

### 13.2 Android

- Develop Android in Android Studio.
- Connect to the local Ktor endpoint for local
  integration testing.
- Use an appropriate host address for emulator or
  physical device networking.

### 13.3 Supabase

- Use the approved Cloud project `melody-development`.
- Use Supabase Dashboard for database administration.
- Use Supabase CLI for approved migration workflow.
- Do not create another Supabase project.
- Do not use Docker or Supabase Local Stack in
  the initial workflow.

### 13.4 Network Security

Local HTTP may be used only for controlled local
development when the platform configuration permits it.

Production communication must use HTTPS/TLS.

## 14. Workflow and Authorization Constraints

D-20-R1 and D-28 remain unchanged.

This amendment does not authorize:

- new Supabase project creation;
- Supabase Branching;
- Docker installation;
- Supabase Local Stack setup;
- remote SQL execution;
- migration deployment;
- schema modification;
- RLS modification;
- Auth configuration modification;
- Storage configuration modification;
- backup or restore;
- destructive database operations;
- Ktor Cloud deployment;
- Git commit or push.

Each operation requires the appropriate task,
review, and Project Owner authorization.

## 15. Task Impact

### T-15G — MusicBrainz Integration

- Ktor foundation.
- MusicBrainz client.
- Request and response DTO.
- Queue coordinator.
- Rate limiter.
- Cache.
- Retry.
- Admin authorization integration.
- Integration tests.

### T-15H — Integration and Security Testing

- API integration tests.
- Supabase JWT validation tests.
- Admin authorization tests.
- Input validation.
- Error handling.
- RLS regression tests.
- Storage regression tests.
- Security evidence.

### T-15I — Performance and Recovery

- Database query performance.
- API response performance.
- Rate limiter concurrency tests.
- Queue recovery tests.
- Cache recovery tests.
- Backup and restore evidence.
- Failure and recovery verification.

## 16. Performance Baseline

D-14 remains unchanged.

| Metric | Target |
|---|---:|
| Simple database query P95 | <= 300 ms |
| API read P95 | <= 1,000 ms |
| API write P95 | <= 1,500 ms |
| Error rate | < 1% |
| Virtual users | 20 |

Measurement environment, workload, sample count,
and evidence must be recorded.

Performance results from local PostgreSQL must not
be presented as Supabase Cloud performance results.

## 17. Open Decisions

The following items remain unresolved:

1. Exact Kotlin and Ktor versions.
2. JDK version.
3. JWT verification implementation.
4. Trusted Admin role lookup.
5. Queue persistence.
6. Queue recovery behavior.
7. Multi-instance rate limiting.
8. Cache persistence.
9. Cache cleanup strategy.
10. Retry parameters.
11. User-Agent contact.
12. Local network configuration.
13. Production hosting and HTTPS.
14. Monitoring and operational logging.

These items must be resolved before the related
acceptance criteria can be closed.

## 18. Acceptance Criteria

This amendment can be accepted when:

- Ktor responsibility is clearly limited.
- Supabase remains the primary backend platform.
- D-20-R1 and D-28 remain respected.
- SRS v0.1 is unchanged.
- Existing nine business tables remain protected.
- JWT validation strategy is approved.
- Admin authorization strategy is approved.
- Queue and rate limiter strategy is documented.
- Cache and retry strategies are documented.
- Local development workflow is feasible.
- Security limitations are documented.
- No unauthorized Cloud operation is performed.

## 19. Review and Approval

**Document:** T-15G-R1 Ktor Architecture Amendment  
**Revision:** R2  
**Status:** PROPOSAL — PENDING FORMAL APPROVAL

**Project Owner:** User

**Project Manager:** AI Project Manager

**Engineer:** Implementation environment / Codex

**Baseline:** Melody SRS v0.1 LOCKED

**Approval note:**

This document is a proposed architecture amendment.
It must not be treated as an approved implementation
authorization until reviewed and approved by the
Project Owner.

Existing approved decisions remain authoritative
until an explicit amendment is approved.
