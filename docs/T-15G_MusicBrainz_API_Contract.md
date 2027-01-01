
# T-15G — MusicBrainz API Integration Contract

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Task:** T-15G — MusicBrainz Integration  
**Revision:** R2 — Documentation Reconciliation  
**Baseline:** Melody SRS v0.1 (LOCKED)  
**Related Requirements:** FR-103, FR-104, FR-105  
**Related Decision:** D-11 — MusicBrainz Rate Limiting  
**Status:** DRAFT — PENDING PM REVIEW AND OWNER APPROVAL

---

## 1. Purpose

Dokumen ini menetapkan kontrak integrasi antara Melody
Backend dan MusicBrainz Public API.

Integrasi digunakan untuk mencari kandidat metadata:

- Artist
- Release (representasi rilis album)
- Recording (representasi rekaman lagu)
- MusicBrainz Identifier (MBID)

MusicBrainz merupakan sumber metadata musik, bukan
layanan streaming audio dan bukan AI.

Hasil pencarian tidak boleh otomatis mengubah katalog
internal Melody. Admin harus meninjau dan menyetujui
kandidat metadata terlebih dahulu.

## 2. Baseline and Authority

Urutan acuan:

1. Melody SRS v0.1.
2. Approved technical decisions T-11E.
3. Approved workflow decisions D-20-R1, D-24, D-25,
   D-26, and D-28.
4. D-11 MusicBrainz rate-limiting decision.
5. Dokumen T-15G ini.

Dokumen ini tidak mengubah SRS v0.1 atau keputusan
yang telah disetujui.

Setiap perubahan terhadap baseline memerlukan proposal
dan persetujuan Project Owner.

## 3. Scope

### 3.1 Included

- Artist search.
- Release search.
- Recording search.
- Lookup by MBID.
- JSON response processing.
- Request validation.
- Loading, Empty, Success, and Error states.
- Cache with 24-hour TTL.
- Centralized request queue.
- Minimum 1.1-second interval between upstream requests.
- User-Agent identification.
- HTTP 503 retry with exponential backoff and jitter.
- Admin review before catalog insertion.
- Logging without sensitive credentials.

### 3.2 Excluded

- Audio streaming from MusicBrainz.
- Audio file downloads from MusicBrainz.
- Automatic catalog insertion.
- Automatic approval of external metadata.
- Replacing Supabase Auth.
- Replacing Supabase PostgreSQL.
- Replacing Supabase RLS or Storage.
- Replacing Android Media3 ExoPlayer.
- Firebase migration.
- Unapproved database schema changes.
- Cloud deployment of Ktor.

## 4. Architecture Boundary

### 4.1 Android

Android remains responsible for:

- Kotlin and Jetpack Compose UI.
- MVVM application structure.
- Admin search interface.
- Displaying MusicBrainz candidates.
- Admin review interaction.
- Application state presentation.
- Audio playback using the approved Android audio
  implementation.

Android must not contain PostgreSQL credentials,
Supabase Service Role Key, or privileged backend secrets.

### 4.2 Supabase

Supabase remains the designated primary backend platform
according to the approved project baseline.

Responsibilities include:

- Authentication.
- User sessions and JWT issuance.
- PostgreSQL database.
- Row Level Security.
- Storage.
- Existing catalog data management.

D-20-R1 specifies the Supabase Cloud development
project `melody-development` on the Free Plan.

D-28 specifies Supabase Dashboard as the database
administration interface in the initial workflow.
pgAdmin is not part of the approved initial workflow.

A local PostgreSQL database may be used only for
isolated testing when appropriate. It must not be
treated as the primary Melody development database.

### 4.3 Ktor

Ktor is proposed as a supporting MusicBrainz integration
service.

Its responsibilities are limited to:

- MusicBrainz HTTP communication.
- Request validation.
- Queue coordination.
- Rate limiting.
- Cache handling.
- Retry handling.
- Response normalization.
- Logging.
- Trusted Admin authorization after an approved
  authentication integration is implemented.

Ktor does not replace Supabase Auth, PostgreSQL, RLS,
or Storage.

Ktor local development does not imply Cloud deployment
or production readiness.

## 5. External API

Base URL:

https://musicbrainz.org/ws/2

Response format:

JSON

All upstream requests must use HTTPS.

### 5.1 Artist Search

Method:

GET

Endpoint:

/artist/

Query parameters:

- query: search expression
- fmt=json

Example:

https://musicbrainz.org/ws/2/artist/?query=Queen&fmt=json

### 5.2 Release Search

Method:

GET

Endpoint:

/release/

Query parameters:

- query: search expression
- fmt=json

Example:

https://musicbrainz.org/ws/2/release/?query=A%20Night%20at%20the%20Opera&fmt=json

MusicBrainz Release is used as the external entity
for album-release metadata.

### 5.3 Recording Search

Method:

GET

Endpoint:

/recording/

Query parameters:

- query: search expression
- fmt=json

Example:

https://musicbrainz.org/ws/2/recording/?query=Bohemian%20Rhapsody&fmt=json

### 5.4 MBID Lookup

Artist:

GET /artist/{mbid}?fmt=json

Release:

GET /release/{mbid}?fmt=json

Recording:

GET /recording/{mbid}?fmt=json

The MBID must be validated as a UUID before being
used in a path.

The application must URL-encode query parameters.
It must not concatenate untrusted query text directly
into an endpoint path.

## 6. Ktor API Contract

The following routes are proposed for the internal
Melody backend service. They are not MusicBrainz
upstream endpoints.

### 6.1 Search

POST /api/v1/musicbrainz/search

Request:

{
  "entity_type": "artist",
  "query": "Queen"
}

Allowed entity_type values:

- artist
- release
- recording

Request validation:

- entity_type is required.
- query must be trimmed.
- query length must be between 1 and 200 characters.
- external_id must not be supplied together with query.
- unknown entity_type must be rejected.
- malformed JSON must be rejected.
- input must be safely encoded for upstream requests.

### 6.2 Lookup

POST /api/v1/musicbrainz/lookup

Request:

{
  "entity_type": "artist",
  "external_id": "550e8400-e29b-41d4-a716-446655440000"
}

Validation:

- entity_type is required.
- external_id must be a valid UUID.
- only supported entity types are accepted.
- query is not accepted in lookup requests.

### 6.3 Authentication Boundary

The endpoint is intended for authorized Admin use.

The backend must not trust:

- role values from request JSON;
- role values supplied only through client headers;
- a client-provided user ID without token verification.

Before Admin endpoints are enabled, the implementation
must verify a Supabase-issued JWT using a trusted
verification method and establish the user's Admin
role from an authoritative source.

The following remain implementation prerequisites:

- JWT verification method and signing-key handling.
- Issuer and audience validation.
- Expiration validation.
- Role lookup or trusted claims strategy.
- Unauthorized and forbidden response behavior.

The Supabase Service Role Key must never be placed
inside the Android application.

Any privileged server-side secret must be stored outside
source control and outside client applications.

Until the authentication design is approved and tested,
the Admin endpoint must not be represented as production
secure or ready for real Admin operations.

## 7. Normalized Response Contract

### 7.1 Success

HTTP 200

{
  "status": "success",
  "source": "musicbrainz",
  "entity_type": "artist",
  "results": [
    {
      "mbid": "valid-musicbrainz-uuid",
      "name": "Queen",
      "disambiguation": null,
      "country": "GB",
      "type": "Group",
      "score": 100
    }
  ]
}

Fields that are not provided by MusicBrainz must be
represented as null or omitted according to the
implemented DTO contract.

The implementation must not invent metadata.

### 7.2 Empty

HTTP 200

{
  "status": "empty",
  "source": "musicbrainz",
  "entity_type": "artist",
  "results": []
}

### 7.3 Release Candidate

A normalized Release candidate should expose, when
available:

- mbid
- title
- status
- date
- country
- barcode
- artist credits
- disambiguation

Missing optional fields must not cause parsing failure.

### 7.4 Recording Candidate

A normalized Recording candidate should expose, when
available:

- mbid
- title
- length
- artist credits
- releases
- disambiguation
- score

Recording length must not be confused with a verified
local audio file duration.

### 7.5 Error

HTTP status must reflect the actual internal API error.

Example:

{
  "status": "error",
  "code": "MUSICBRAINZ_UNAVAILABLE",
  "message": "MusicBrainz service is temporarily unavailable",
  "request_id": "request-correlation-id"
}

Error responses must not expose:

- database passwords;
- JWT values;
- Service Role Key;
- internal stack traces;
- secret environment variables.

## 8. Application States

The Android integration must support:

### Loading

Request is being processed.

### Empty

Request succeeded but no candidate was found.

### Success

One or more candidates were returned.

### Error

Request failed because of validation, authentication,
network, upstream, or processing errors.

The UI must not treat an error as an empty result.

## 9. Rate Limiting and Queue

Reference: D-11.

Required interval:

Minimum 1,100 milliseconds between consecutive
MusicBrainz upstream requests.

Requirements:

1. Every upstream request passes through a centralized
   queue coordinator.
2. Requests must be serialized according to the
   approved rate-limiting mechanism.
3. Concurrent callers must not bypass the coordinator.
4. Cache hits must not generate upstream requests.
5. Retry requests must pass through the same coordinator.
6. Queue failures must be observable and logged.
7. Rate limiting must not rely only on independent
   Android device timers.

A single local Ktor process can coordinate requests
handled by that process only.

It does not prove cross-instance or cross-host global
coordination.

Production multi-instance coordination remains an open
architecture item until a shared coordination mechanism
is approved and tested.

Queue durability and recovery after process restart
must be explicitly evaluated before acceptance.

An in-memory queue must not be described as durable.

## 10. Cache

Required TTL:

24 hours.

Cache key must distinguish:

- entity type;
- normalized query or MBID;
- relevant search parameters.

Requirements:

1. Cache hit must avoid an upstream request.
2. Expired cache entries must not be treated as valid.
3. Failed upstream requests must not be stored as
   successful metadata.
4. Cache entries must preserve entity type.
5. Cache behavior must be testable.
6. Cache storage and restart behavior must be documented.

The final cache persistence mechanism is pending
architecture review.

An in-memory cache is not durable across process restart.
It must not be represented as persistent storage.

## 11. Retry Policy

HTTP 503 must use exponential backoff and jitter.

Requirements:

- retry attempts must be bounded;
- retry delays must increase exponentially;
- jitter must be applied;
- retry requests must use the centralized rate limiter;
- retry outcome must be logged;
- terminal failure must be returned to the caller.

HTTP 429 must respect a valid upstream Retry-After
header when provided, while still respecting the
centralized rate limiter.

Exact retry parameters, including base delay,
maximum delay, attempt limit, and jitter algorithm,
must be proposed, approved, and recorded before
implementation acceptance.

HTTP 400 and other non-retryable client errors must
not be retried blindly.

## 12. User-Agent

Every MusicBrainz request must include a valid
application-identifying User-Agent.

Format:

Melody/{version} ({contact})

The final contact address must be an address controlled
by the project owner or project team.

A placeholder or example address must not be used
for production requests.

The final version and contact must be documented
before external integration acceptance.

## 13. Admin Review

Workflow:

1. Admin submits a metadata search.
2. Backend validates the request and authorization.
3. Backend obtains candidate metadata.
4. Android displays candidates.
5. Admin reviews the candidate.
6. Admin approves or rejects the candidate.
7. Only an approved candidate can proceed to the
   existing catalog management process.

A MusicBrainz result must never automatically overwrite
existing catalog metadata.

Catalog writes must continue to follow the existing
Supabase authorization and RLS design.

## 14. Logging

Permitted log fields:

- request ID;
- entity type;
- request timestamp;
- response status;
- cache hit or miss;
- retry count;
- upstream HTTP status;
- processing duration.

Do not log:

- passwords;
- JWT values;
- Service Role Key;
- private database connection strings;
- other sensitive credentials.

## 15. Local Development

The initial development arrangement is:

- Ktor source code developed in Visual Studio Code.
- Android application developed in Android Studio.
- Supabase Cloud `melody-development` remains the
  designated development project.
- Supabase Dashboard remains the approved database
  administration interface.
- Docker and Supabase Local Stack are not part of
  the initial workflow.
- A local PostgreSQL database may be used for isolated
  tests only and is not the primary Melody database.

The Ktor local service may be accessed from an Android
emulator or a reachable physical device using an
appropriate local network configuration.

Local HTTP is development-only. Production communication
must use HTTPS/TLS.

No Ktor Cloud deployment is authorized by this document.

## 16. Acceptance Criteria

T-15G may be submitted for acceptance when:

- Artist search works.
- Release search works.
- Recording search works.
- MBID lookup works.
- Request validation is tested.
- JSON response processing is tested.
- Loading, Empty, Success, and Error states work.
- Cache TTL is 24 hours and is verified.
- Centralized rate limiting of at least 1.1 seconds
  is demonstrated.
- Queue behavior under concurrent requests is tested.
- Queue restart and failure behavior are documented.
- HTTP 503 retry uses approved exponential backoff
  and jitter.
- HTTP 429 behavior is tested.
- User-Agent uses verified project contact information.
- Admin authorization is securely verified.
- Admin approval is required before catalog insertion.
- No credential is exposed to Android.
- Existing SRS and approved decisions remain unchanged.
- Test evidence is available.

A local single-process test does not prove production
multi-instance coordination.

## 17. Open Items

- Formal approval of Ktor architecture amendment.
- Supabase JWT verification implementation.
- Trusted Admin role verification.
- Queue persistence and recovery strategy.
- Multi-instance rate-limiting strategy.
- Cache persistence strategy.
- Final retry parameters.
- Final User-Agent contact.
- Local network configuration.
- Production hosting and HTTPS strategy.
- Full integration testing against the approved
  Supabase development project.

## 18. Review Status

**Document:** T-15G MusicBrainz API Integration Contract  
**Revision:** R2  
**Status:** DRAFT — PENDING PM REVIEW AND OWNER APPROVAL  
**Baseline:** Melody SRS v0.1 LOCKED  
**Project Owner:** User  
**Project Manager:** AI Project Manager
