# T-15A — Backend Implementation Readiness & TBD Resolution

**Project:** Melody — Aplikasi Katalog dan Pemutar Musik Berbasis Mobile  
**Status:** APPROVED FOR DOCUMENTATION — Owner approval to document (30 December 2026)  
**Scope:** Backend implementation readiness inventory and just-in-time TBD resolution policy  
**Governing baseline:** SRS Melody v0.1 (locked), T-11B, T-11E, T-12D–T-12I, and T-12B-R6 / D-20-R1

## 1. Purpose

T-15A audits backend implementation readiness by identifying unresolved technical decisions, dependencies, risks, and evidence required before each implementation task.

T-15A does not modify the approved design baseline and does not authorize implementation.

## 2. Governing Principles

1. SRS Melody v0.1 remains locked and unchanged.
2. T-11B remains the accepted database design baseline.
3. T-11E remains the reference for approved technical decisions.
4. T-12D through T-12I remain the accepted backend design specifications.
5. Approved decisions must not be reopened without a documented reason and required Owner approval.
6. TBDs are resolved just before the implementation task that depends on them.
7. Every decision that changes or clarifies the baseline must be documented.
8. GitHub is the source of truth for repository changes and implementation evidence.
9. No local Supabase Stack/Docker is introduced into the initial workflow.
10. Remote Supabase changes require a bounded task and explicit Project Owner approval.

## 3. Readiness Inventory

Status meanings:
- **APPROVED BASELINE:** an existing approved decision remains applicable.
- **RESOLVED:** a previously open decision has been decided and documented.
- **TBD:** a decision is still open.
- **NOT VERIFIED:** actual evidence or environment state has not been verified.
- **DEFERRED:** not needed by the current task; this does not mean approved.
- **BLOCKED:** dependent work cannot proceed until the item is resolved.

### 3.1 Database foundation

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| DB-01 | Database-generated UUID using gen_random_uuid() | APPROVED BASELINE — D-18 | T-11E; T-15B |
| DB-02 | users.id equals auth.users.id | APPROVED BASELINE | T-11B, T-12D; T-15B/T-15C |
| DB-03 | Composite FK Song–Album–Artist | APPROVED BASELINE | T-12E; T-15B |
| DB-04 | Query-driven physical index strategy | APPROVED BASELINE | T-11E D-04, T-12E; T-15B |
| DB-05 | Display-name punctuation and Unicode length rules | TBD | T-12D/T-12F; T-15C |
| DB-06 | users.avatar reference format and mapping | TBD | T-12D/T-12H; T-15E |

The accepted data dictionary defines nine tables and 41 columns. T-15A does not propose additional tables or columns.

### 3.2 Authentication and profile provisioning

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| AUTH-01 | Signup metadata key for display_name | TBD | T-12F; T-15C |
| AUTH-02 | Punctuation allowlist | TBD | T-12F; T-15C |
| AUTH-03 | Unicode length calculation | TBD | T-12F; T-15C |
| AUTH-04 | Internal whitespace normalization | TBD | T-12F; T-15C |
| AUTH-05 | Provisioning function owner and privilege model | TBD | T-12F; T-15C |
| AUTH-06 | Secure function search_path | TBD | T-12F; T-15C |
| AUTH-07 | EXECUTE grants and direct invocation restrictions | TBD | T-12F; T-15C |
| AUTH-08 | Safe provisioning error handling and observability | TBD | T-12F; T-15C |
| AUTH-09 | Retry and duplicate provisioning behavior | TBD | T-12F; T-15C |
| AUTH-10 | Auth verification and Android profile-readiness contract | TBD | T-12F/T-12I; T-15F |
| AUTH-11 | SMTP provider/domain and operational setup | TBD | T-11E D-10; before Auth configuration |
| AUTH-12 | First Admin operational procedure | TBD | T-11E D-17; before Admin provisioning |

Retained approved requirements:
- Email confirmation is mandatory.
- Password reset and email-change confirmation are enabled.
- Anonymous sign-in is disabled.
- Signup profile role is always user.
- No email fallback or placeholder is used for display_name.
- Provisioning failure must roll back the Auth insert transaction that triggered it.
- Custom SMTP is required from the start; provider/domain configuration remains an operational TBD.

### 3.3 RLS and database privileges

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| RLS-01 | Trusted Admin role helper/claim mechanism | TBD | T-12G; T-15D |
| RLS-02 | Helper function owner | TBD | T-12G; T-15D |
| RLS-03 | Function privilege and secure search_path | TBD | T-12G; T-15D |
| RLS-04 | Recursive RLS prevention | TBD | T-12G; T-15D |
| RLS-05 | Restricting user updates to non-role profile fields | TBD | T-12G; T-15D |
| RLS-06 | FORCE ROW LEVEL SECURITY decision per table/role | TBD | T-12G; T-15D |
| RLS-07 | Database/API role minimum-privilege matrix | TBD | T-12G; T-15D |
| RLS-08 | Trusted Play History recording path | TBD | T-12G/T-12I; T-15D |
| RLS-09 | Enforcement of D-13 playback threshold | TBD | T-11E D-13/T-12G; T-15D |
| RLS-10 | Audit of existing policies on the target project | NOT VERIFIED | Before remote RLS changes |

RLS must be distinguished from SQL privileges, constraints, and business validation. A row-level UPDATE policy alone does not protect the users.role column. The implementation design must explicitly address column-level privilege or an approved trusted update mechanism.

### 3.4 Supabase Storage

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| ST-01 | Physical names for the three buckets | TBD | T-12H; T-15E |
| ST-02 | Object/folder naming convention | TBD | T-12H; T-15E |
| ST-03 | Audio signed URL expiry | TBD | T-12H; T-15E |
| ST-04 | Signed URL refresh/retry behavior | TBD | T-12H; T-15E |
| ST-05 | Trusted file content validation mechanism | TBD | T-12H; T-15E |
| ST-06 | MB-to-byte interpretation of size limits | TBD | T-12H; T-15E |
| ST-07 | Object replacement/versioning strategy | TBD | T-12H; T-15E |
| ST-08 | Upload and database-reference consistency | TBD | T-12H; T-15E |
| ST-09 | Orphan object detection and cleanup | TBD | T-12H; T-15E |
| ST-10 | Avatar mapping | TBD | T-12D/T-12H; T-15E |
| ST-11 | Public artwork cache/invalidation behavior | TBD | T-12H; T-15E |
| ST-12 | Recovery when upload succeeds but row update fails | TBD | T-12H; T-15E |

The approved logical categories remain private Catalog Audio, public Album Artwork, and public Artist Images. Logical categories must not be treated as finalized physical bucket names. D-05 through D-09 and their approved file-size/MIME constraints remain in force.

### 3.5 Integration and external service

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| INT-01 | Android–Supabase operation contracts | TBD | T-12I; T-15F |
| INT-02 | Request/response and nullable-field mapping | TBD | T-12D/T-12I; T-15F |
| INT-03 | Client-safe error mapping | TBD | T-12I; T-15F |
| INT-04 | Pagination/filtering contract where required | TBD | T-12I; T-15F |
| MB-01 | Centralized MusicBrainz rate limiter/queue | TBD | T-11E D-11/T-12I; T-15G |
| MB-02 | Cache TTL | TBD | T-12I; T-15G |
| MB-03 | Retry limit | TBD | T-12I; T-15G |
| MB-04 | 503 exponential backoff and jitter implementation | APPROVED BASELINE — implementation detail TBD | D-11; T-15G |
| MB-05 | User-Agent implementation | APPROVED BASELINE — implementation detail TBD | D-11; T-15G |

D-11 remains the baseline: centralized minimum 1.1-second spacing between requests, queueing, identifying User-Agent, 503 exponential backoff with jitter, and caching. No decision requires an Edge Function; the integration mechanism must not be invented outside an approved task.

### 3.6 Performance and recovery

| ID | Item | Status | Source / dependency |
|---|---|---|---|
| PERF-01 | Benchmark dataset and volume | TBD | T-12I; T-15I |
| PERF-02 | Benchmark endpoints/operations | TBD | T-12I; T-15I |
| PERF-03 | Benchmark duration and request volume | TBD | T-12I; T-15I |
| PERF-04 | Benchmark tooling and environment | TBD | T-12I; T-15I |
| REC-01 | Non-empty database restore validation | NOT VERIFIED | T-12C/T-12I; T-15I |
| REC-02 | Restore evidence for Auth and Storage scope | NOT VERIFIED | T-12I; T-15I |
| REC-03 | Operational recovery procedure/runbook | TBD | T-12I; T-15I |
| OPS-01 | Secret handling and incident procedure | TBD | T-12I; before secret-bearing configuration |
| OPS-02 | Admin operational runbook | TBD | T-12I; before Admin operations |

D-14 remains an acceptance target, not an achieved measurement:

| Metric | Target |
|---|---:|
| Simple database query P95 | ≤ 300 ms |
| API read P95 | ≤ 1,000 ms |
| API write P95 | ≤ 1,500 ms |
| API error rate | < 1% |
| Virtual users | 20 |

Existing T-12C evidence does not establish full recovery readiness. The documented local restore validation covered an archive with albums and songs tables and no row data. It does not prove non-empty data, Auth, Storage objects/configuration, or full Supabase recovery.

## 4. Just-in-Time TBD Resolution Policy

Each TBD is handled as follows:

1. **Identify:** locate the TBD and its source document.
2. **Determine dependency:** identify the implementation task that requires the decision.
3. **Analyze:** prepare feasible options, security implications, complexity, and risks.
4. **Recommend:** PM provides a recommendation with rationale.
5. **Approve:** obtain Project Owner approval where the decision affects the approved baseline or requires Owner authority.
6. **Document:** record the decision in the relevant decision register/task document.
7. **Verify:** confirm the decision is consistently reflected in the implementation task and its acceptance criteria.

A TBD may be marked RESOLVED only after the decision is approved by the required authority and documented. If a decision is not required by the current task, it may be marked DEFERRED with a reason and the task that will revisit it. DEFERRED does not mean approved.

## 5. Implementation Dependency Mapping

| Task | Required readiness before implementation |
|---|---|
| T-15B — Database Migration Foundation | DB-01–DB-04 retained; target project identity and existing schema/state audited; migration scope and verification plan approved |
| T-15C — Auth & Profile Provisioning | AUTH-01–AUTH-09 resolved; SMTP and first Admin operational details addressed when relevant |
| T-15D — RLS & Database Privileges | RLS-01–RLS-10 resolved or explicitly scoped; T-15C dependencies verified |
| T-15E — Storage Implementation | ST-01–ST-12 resolved for the objects and flows in scope |
| T-15F — Backend Integration Contract | INT-01–INT-04 documented against approved SRS/data dictionary and actual approved backend design |
| T-15G — MusicBrainz Integration | MB-01–MB-05 resolved sufficiently for the integration scope |
| T-15H — Integration & Security Testing | Relevant implementation is available; positive and negative tests and safe test data are approved |
| T-15I — Performance & Recovery Validation | PERF-01–PERF-04 and REC-01–REC-03 resolved with an approved test environment and evidence plan |

This is a dependency map, not permission to start any implementation task. PM must re-evaluate readiness at each task boundary.

## 6. Risk Register

| Risk | Potential impact | Required control |
|---|---|---|
| TBD decided unilaterally | Approved design changes without authority | PM recommendation and Owner approval |
| Wrong Supabase target | Remote changes affect unintended project | Verify project identity before every remote operation |
| Unsafe provisioning privileges | Privilege escalation or account inconsistency | Security review and negative tests |
| RLS helper recursion or excessive grants | Incorrect access or provisioning failures | Review function ownership, search_path, grants, and tests |
| Untrusted playback recording | Invalid Play History and D-13 violation | Trusted enforcement and playback tests |
| Expired signed URL | Audio playback failure | Explicit expiry, refresh, and retry contract |
| Invalid file content | Unsafe or incorrect Storage objects | MIME, extension, size, and content validation |
| Backup assumed ready without evidence | Failed recovery | Restore validation for the declared scope |
| Secret committed to Git | Credential exposure | Diff review, secret scanning/handling, incident procedure |

## 7. GitHub Documentation Requirements

Target path:

`docs/T-15A_Backend_Implementation_Readiness_TBD_Resolution.md`

The document is to be added through a dedicated branch and Pull Request. The PR must be reviewed before any merge decision.

This documentation task does not authorize:
- SQL or migration creation/execution.
- Supabase schema, Auth, RLS, Storage, or project configuration changes.
- Deployment or remote operations.
- Android source-code implementation.
- Destructive operations or data deletion.

## 8. Acceptance Criteria

- [x] Just-in-time resolution selected by the Project Owner.
- [x] Governing baseline and scope boundaries documented.
- [x] TBD categories from T-12D–T-12I inventoried.
- [x] Implementation dependencies mapped.
- [x] Risk register documented.
- [x] Status definitions and resolution workflow documented.
- [x] Authorization boundaries stated.
- [ ] Document committed to a dedicated GitHub branch.
- [ ] Pull Request opened and verified.
- [ ] PM review of repository evidence completed.
- [ ] Project Owner accepts the repository version after review.

## 9. PM Disposition

**PM recommendation: READY FOR OWNER REVIEW AS A DOCUMENTATION BASELINE.**

T-15A provides a controlled method to manage open decisions during phased backend implementation. It does not declare the backend fully implementation-ready. Readiness must be reassessed for each task using its dependencies and evidence.

## 10. Revision History

| Version | Description |
|---|---|
| v0.1 | Initial T-15A readiness inventory and just-in-time TBD resolution policy |
| v1.0 | Owner-approved documentation draft prepared for GitHub PR review |

## Owner Approval Record — 30 December 2026

The Project Owner approved the T-15A document for GitHub documentation and Pull Request review. This approval is limited to documenting the readiness inventory and resolution policy. It does not authorize backend implementation, remote Supabase operations, deployment, or merging the Pull Request.
