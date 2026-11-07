# Avenize polyglot data foundation

**Status:** implementation branch; not deployed and no production resources changed.  
**Repository baseline:** `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0`.  
**Branch:** `feat/polyglot-data-foundation`.

## Architectural decision

Avenize uses polyglot persistence only where a workload has a demonstrated need. PostgreSQL/Supabase remains the authoritative system of record for tenant, identity, CRM, projects, finance, inventory, HR, permissions, approvals, and accounting. Secondary stores are derived, rebuildable projections; they must never become a second ledger.

## Existing infrastructure verified

- Supabase production project `kgsgqvatyleetyquffya` is PostgreSQL 17.6 and healthy.
- Existing domain tables include `documents`, `business_events`, `entity_relationships`, `business_ontology`, and `authority_graph`.
- The app currently uploads document content to the private Supabase Storage bucket named `documents`; database rows store the object path.
- Cloudflare account already has R2 bucket `avenize-26`.
- No Cloudflare Vectorize index or KV namespace was returned by read-only inventory.
- The PostgreSQL `vector` extension is not installed in production.
- Read-only aggregate inventory returned 2 relationship edges (both `member_of`), 90 ontology aliases, 0 active authority rules, and 39 business events. There are 39 active staff rows across 39 businesses, but 0 deals, invoices, payments, leads or tasks. All 39 events were marked processed with no recorded processing errors. The live registry had no `handler_derive_relationships` registrations, explaining why the graph did not expand beyond two staff-membership edges. The live registry has no unique `(event_type, handler_fn)` constraint and no `description` column; the staged registration migration was adjusted to reconcile using only columns that exist and without an ON CONFLICT target.
- Live event breakdown: 34 `EmployeeJoined`, 2 `lead_created`, 2 `task_created`, and 1 `EmployeeExited`. The two lead and two task records referenced by historical events no longer exist in their source tables, so the staged backfill will not create orphan edges; future events will map live foreign-key relationships.

This means Avenize already has the relational, event, and graph-shaped foundations. Do not create duplicate stores for those capabilities.

## Target responsibilities

| Workload | Initial technology | Authority and constraints |
|---|---|---|
| Relational transactions | Supabase PostgreSQL | Sole source of truth; financial posting remains transactional |
| Business graph | Existing `entity_relationships`, `business_ontology`, `authority_graph` | Tenant-scoped edges; preserve provenance and confidence |
| Business memory / semantic search | pgvector in PostgreSQL | Derived index only; RLS enforced on every result |
| Documents and media | Existing private Supabase Storage initially; evaluate R2 migration | Keep object paths private; never expose bucket credentials |
| Key-value / cache | Add only after measured cache need; KV is not strongly consistent | Never cache authorization decisions or financial truth |
| High-volume event analytics | Existing `business_events`; consider Analytics Engine / ClickHouse before Cassandra | Keep event source and analytical projections distinct |

## Vector model decision

Use Cloudflare Workers AI `@cf/baai/bge-m3` as the initial multilingual embedding candidate. Cloudflare documents 100+ language support and 1,024-dimensional vectors. The first implementation uses pgvector with `extensions.vector(1024)`, avoiding a separate Vectorize service and avoiding cross-store tenant authorization complexity.

Model changes require a new embedding version and a controlled re-index. Never compare embeddings from different model versions in the same similarity space.

## Implemented in this branch

1. Additive migration for `business_knowledge_chunks` with tenant ownership, source provenance, content hash, model/version metadata, and 1,024-dimensional embeddings.
2. HNSW cosine index for semantic retrieval.
3. RLS SELECT policy scoped through `get_current_staff()`.
4. Authenticated users receive read-only access; ingestion writes are reserved for the trusted service role.
5. Search RPC is `SECURITY INVOKER`, so the caller's RLS remains in force. It caps result count at 50 and returns similarity plus source provenance.
6. Added authenticated manual-note ingestion, semantic search, and creator-authorized deletion in `supabase/functions/business-memory/index.ts`. It verifies the user JWT, derives business membership from the user-scoped `staff` query, never accepts caller-supplied `business_id`, uses Cloudflare Workers AI for embeddings, and writes only through a service-role client after the membership check. Search uses the caller JWT and the `SECURITY INVOKER` RPC.
7. Existing notes can only be replaced or deleted by their creator. Search output omits the internal `created_by` user identifier.
8. Added validation tests for UUIDs, text normalization, and embedding dimensions. Added typed frontend service wrappers for index, search, and delete.
9. Added a Sarah Business Memory panel for explicit note creation, semantic search, and creator-authorized deletion; integrated it into the canonical Ask Avenize page.
10. Added a durable per-user rate limiter in a private schema for note indexing, search, and deletion; request bodies are bounded by actual UTF-8 byte length, not only the optional Content-Length header.
11. Sarah now attempts tenant-scoped retrieval of relevant saved manual notes for each question when the embedding provider is configured; retrieval degrades safely when the provider is unavailable and labels saved notes as user-submitted context to verify against current records.
12. Manual-note source identifiers are deterministically namespaced per creator to prevent two users choosing the same UUID and colliding on a tenant-shared upsert key. Creator identity is stored in a dedicated database column that authenticated members cannot select; the search RPC does not return it.
13. Added frontend component tests for the panel. These tests and the Edge Function checks have not yet been observed passing.
14. Added a SQL security-invariant test for RLS, tenant policy, creator-column denial, anonymous denial, RPC execution grants, and private rate-limit schema boundaries.
15. Sarah's memory retrieval now requires an active staff membership, matching the dedicated business-memory Edge Function.
16. Added a Business Graph tab to Governance & Memory using the existing tenant-authorized `graph_overview` RPC; it displays node/edge counts and connected hubs without exposing raw entity IDs.
17. Added a tenant-scoped relationship explorer: it searches people, contacts, leads and tasks through `business_search`, traverses inbound and outbound relationships up to three graph steps through `business_relationships`, and displays relationship labels without rendering raw entity IDs. Traversal depth is capped at five in SQL and each call returns at most 200 neighbors.
18. Added focused UI tests for graph counts, access denial, unavailable-RPC fallback, and relationship traversal.
19. Added a staged graph-event repair migration that registers relationship derivation for DealWon, PaymentReceived, EmployeeJoined, lead_created, and task_created. It backfills only the graph projection from existing events and deliberately does not replay unrelated workflows.
20. Added SQL invariants for the graph handler's SECURITY DEFINER status, internal-only execute permissions, five active event registrations, and tenant guards on the directed/bidirectional graph and business-search RPCs.
20. Registered the vector and graph migrations plus their schema/RPC contracts in the repository governance manifests.
22. Updated both GitHub database workflows and the zero-cost local verification script to use the pgvector-enabled PostgreSQL 15 image; created the Supabase `extensions` schema in the CI shim and wired both SQL security assertion files into the CI and local database runs.
23. Added streaming UTF-8 request-body size enforcement and Deno tests for normal, oversized, and multibyte request bodies.
24. Added a no-secret full-text search fallback, Sarah retrieval fallback, and UI labeling so text relevance is not misrepresented as semantic similarity; added SQL and frontend tests.
25. No automatic document ingestion or object-storage migration is enabled; existing document uploads, business events, CRM, accounting and production workflows remain untouched.

## Next implementation stages

### Stage 1 — Safe ingestion and retrieval
- [x] Add authenticated manual-note ingestion and semantic search Edge Function.
- [x] Derive tenant identity from the verified user's active staff membership; ignore caller-supplied tenant IDs.
- [x] Keep the initial source class limited to explicitly submitted manual notes; no payroll, HR, finance, secrets, or private document ingestion.
- [x] Generate embeddings, store content hashes and model version, and make retries idempotent through the unique source key.
- [x] Add a frontend service wrapper using the logged-in Supabase client.
- [x] Add the Business Memory controls to Sarah and connect saved-note retrieval to Sarah's answer flow (optional until provider secrets are configured).
- [x] Add focused frontend component tests for save, search, and creator deletion (execution still pending).
- [x] Add SQL assertions for RLS, tenant policy, creator-column privacy, and rate-limit function grants.
- [x] Surface existing business graph overview in Governance & Memory and add focused UI tests.
- [x] Add graph event-handler registration and safe graph-only historical backfill for supported event types; SQL rehearsal still pending.
- [ ] Add the required Edge Function secrets (`CF_ACCOUNT_ID`, `CF_API_TOKEN`) in a non-production rehearsal project; no secret configuration or paid usage has been authorized/performed.
- [x] Add durable per-user operation limits and actual request-body byte bounds.
- [ ] Verify cross-tenant denial with two real tenant JWTs, creator ownership, rate limiting, and service-role ingestion.
- [ ] Verify authenticated column-level SELECT cannot read `created_by`, while the invoker search RPC still works under RLS.
- [ ] Rehearse migration and function in a disposable PostgreSQL 17 / Supabase project before any production release.

### Stage 2 — R2 document migration
- Keep Supabase Storage as the current source until a complete copy, checksum, ACL, rollback, and signed-download plan is verified.
- R2 bucket `avenize-26` exists, but no binding or application cutover is included in this change.
- Use short-lived signed operations or authenticated Worker proxying; presigned URLs are bearer credentials.
- Preserve database object paths and access checks; do not make HR, payroll, contracts, or customer documents public.

### Stage 3 — Graph intelligence
- Reuse the existing graph tables and canonical ontology.
- Add provenance, confidence, source-event references, and bounded traversal only where missing.
- Verify all graph reads/writes are business-scoped. Existing graph functions and policies require independent security review before expansion.

### Stage 4 — Cache and event analytics
- Introduce cache only after measuring repeated expensive reads. Cache keys must include tenant and authorization context; sensitive values should not be cached.
- KV is eventually consistent and suitable for write-rarely configuration, not sessions requiring immediate revocation or financial state.
- Use existing business events and analytics projections first. Consider ClickHouse / Analytics Engine for OLAP; Cassandra/ScyllaDB only if measured ingestion and retention needs justify operating another database.

## Edge Function runtime configuration

The `business-memory` function requires `CF_ACCOUNT_ID` and `CF_API_TOKEN` in addition to the Supabase runtime variables. It must be deployed with platform JWT verification enabled. `scripts/deploy_edge_functions.sh` now includes it in the `VERIFY_JWT` allowlist. Do not set secrets or deploy this function to production as part of this branch. The initial ingestion operation accepts only explicit `manual_note` content; private document ingestion and automatic indexing are deliberately not enabled.

## Current verification status

- Latest branch head at this update: `f7c02be3f347267f66dc03a9d51f84af3e7bb5d9`.
- The live migration runner reapplies each SQL file individually with psql autocommit; it does not skip already-applied files. Event-handler registration in migrations 058, 071, 087 and 109 was made compatible with the live registry, which lacks the description column and unique event/handler index. The final late migration conservatively deduplicates registrations and restores the intended unique index while preserving owner-disabled handlers.
- Earlier PR #665 CI runs reported failures across CI/security/UX jobs. Job logs were not retrievable (`BlobNotFound`), so causes remain unknown.
- The latest workflow set for branch head `051819b3dca8a59d6e3d38df8e7e14280466b304` has two security/schema workflows queued and multiple completed failures across CI, chain verification, CodeQL, UX and feature gates. Every returned job has `steps: null` and `logs_url: null`; no command-level result can be inferred. This is consistent with the documented runner-allocation exhaustion, not proof the code passed or failed. No test pass, migration rehearsal, tenant JWT matrix, independent review, deployment, or production activation is claimed. The two SQL assertion files are wired into both database CI workflows and local verification, but have not been observed passing.
- The earlier chain-verification run failed. Its job logs were unavailable. A concrete test-environment gap was found: the workflow used vanilla `postgres:15` while the new migration requires pgvector; the workflow now uses `pgvector/pgvector:pg15` and creates the `extensions` schema. A standalone-feature registry entry was also added after the feature-registry gate failed on the unregistered feature. These fixes await a fresh CI result.
- Supabase `avenize-staging` is PostgreSQL 17.11 but currently INACTIVE; migration-list retrieval timed out. It has not been restored because restoration may incur charges and no explicit cost approval exists.

## Release and verification gates

- No production DDL, migration application, R2 binding, KV creation, Vectorize creation, Worker deployment, or billing change is part of this branch.
- Run migration from a clean PostgreSQL 17 rehearsal and against a disposable clone of the live schema before approval.
- Run Supabase security and performance advisors after rehearsal.
- Verify RLS for anonymous, authenticated tenant A, authenticated tenant B, and service role.
- Verify search function is SECURITY INVOKER, cannot cross tenant boundaries, rejects oversized result limits by capping at 50, and returns no unembedded rows.
- Verify idempotent upsert, deletion propagation, stale embedding invalidation, retry behavior, and model-version reindex.
- Confirm all existing migrations and app tests pass before opening a non-draft release PR.
- Independent review is required; author-run tests are not certification.

## Decision log

- **No Cassandra/ScyllaDB now:** current event volume and retention requirements have not been shown to need it.
- **No separate Neo4j now:** Avenize already has graph-shaped tables and recursive traversal in PostgreSQL.
- **No Cloudflare Vectorize now:** pgvector keeps semantic rows under the same RLS boundary as authoritative business data.
- **No KV now:** no specific hot-read workload or measured latency target has been established.
- **R2 is a future migration, not an immediate cutover:** existing app flows depend on the private Supabase Storage bucket.

## Data-store responsibilities and business value

| Data-store pattern | Avenize role | Business value | Current decision |
|---|---|---|---|
| Relational database | Supabase PostgreSQL remains the authoritative record for businesses, staff, customers, CRM, projects, finance, HR and permissions | ACID transactions, foreign keys, tenant RLS, reporting and trustworthy records | **In use; keep as source of truth** |
| Object storage | Supabase Storage holds private uploads; existing Cloudflare R2 bucket is an available object store for future large assets/exports | Durable low-cost binary storage, signed access, checksums and lifecycle rules without bloating relational rows | **In use through Supabase Storage; R2 migration deferred** |
| Graph | Existing entity_relationships, business_ontology, authority_graph plus event-derived links | Shows who/what is connected, customer-to-deal-to-invoice paths, task/project/staff links, authority and downstream impact | **In use; event registration and exploration being completed** |
| Vector | pgvector embeddings and HNSW similarity search; indexed full-text fallback remains available | Sarah can retrieve decisions and context by meaning, not only exact keywords; pending embeddings remain searchable | **Code implemented; migration/rehearsal pending** |
| Key-value | No dedicated Cloudflare KV namespace currently exists | Fast disposable cache, low-latency feature/config lookups and idempotency hints; not a substitute for authoritative permissions or transactional balances | **Not provisioned; add only after a measured latency/cache requirement** |
| Wide-column | No Cassandra/ScyllaDB cluster | High-volume append workloads and predictable partition-key access at very large scale | **Not justified by current workload; avoid operational duplication** |

### Cross-store rules

- Every business-owned record and derived index must retain business_id scope. A derived graph edge, vector match or object key must never grant access that the source record did not grant.
- PostgreSQL owns authoritative metadata, access policy, lifecycle state and audit references. Object stores own bytes; vector indexes own derived embeddings; graph tables own derived relationships.
- Derived data must be rebuildable from source records/events. It must not become the sole authority for payments, payroll, permissions, inventory quantities or approvals.
- Use an outbox/event pattern for cross-store updates. Record the source event ID, source record version/hash and processing status so retries are idempotent and deletions can propagate.
- Object storage keys must be tenant-prefixed, private by default, and accessed through short-lived signed URLs after a server-side permission check. Store checksum, content type, size and retention metadata in PostgreSQL.
- Vector and graph retrieval are advisory context. Sarah must distinguish retrieved notes from current authoritative business records and must not treat a semantic match as proof.
- KV may cache non-sensitive derived reads, but authorization must be rechecked against PostgreSQL; never cache payroll, financial balances, session authority or tenant membership without an explicit invalidation design.
- A wide-column store is a future scale option only after measured sustained write volume, partition design, retention needs and PostgreSQL bottlenecks justify its operational cost.

### Recommended adoption sequence

1. Keep PostgreSQL as the business source of truth and close tenant/RLS invariants.
2. Complete graph event wiring and backfill from existing events; add source-to-edge lifecycle tests.
3. Complete pgvector rehearsal and activate semantic retrieval only after a cost/quota review; retain text search as a no-secret fallback.
4. Keep private documents in the existing object store; consider R2 only for a defined workload with ACL parity, checksum, rollback and signed-URL evidence.
5. Add KV only for a measured cache or coordination requirement, with TTL, invalidation and tenant namespace rules.
6. Reconsider wide-column only after production metrics show PostgreSQL cannot economically handle the target event/write workload.

