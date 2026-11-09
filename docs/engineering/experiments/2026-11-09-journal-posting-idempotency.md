# Database Experiment 001 — Journal Posting Idempotency

**Status:** SOURCE REVIEW COMPLETE · RUNTIME EXPERIMENT NOT YET RUN  
**Decision:** INVESTIGATE · NO PRODUCTION CHANGE PROPOSED  
**Reference collection:** [Build Your Own X](https://github.com/codecrafters-io/build-your-own-x)  
**Avenize subsystem:** Finance / double-entry journal posting

## 1. Question

Does `public.avenize_post_journal_entry` preserve the correct financial result when the same request is retried, when two identical requests race, and when a caller accidentally reuses an idempotency key for a different payload?

This is a high-impact systems question because duplicate or mismatched journal postings can corrupt the accounting trail.

## 2. Source baseline inspected

Repository baseline: `fix/convergence-required-migrations` (the branch used as the base for the Systems Lab PR).

| Source | Blob SHA | What it establishes |
|---|---|---|
| `supabase/migrations/20260910004000_thick_core_fix_transaction_idempotency_scope.sql` | `9cc4bf94cdb0d3309293a2ca8c6b827879330ad9` | Current journal-posting function definition and unique index |
| `supabase/migrations/20260910003050_thick_core_transactional_idempotency_guards.sql` | `3e64ce7925880d3f3a8456ca916a6bd1f5aeb2e8` | Earlier implementation; superseded by the 040 migration |
| `supabase/migrations/20260910003000_thick_core_invoice_posting_v1.sql` | `48ab83cc56a7161e4a3c1f18e4e5dd38d4f652a7` | Invoice posting calls the canonical journal function |
| `tests/database/14_event_bus_duplicate_processing.sql` | `0dfe8c9eba3893958bbdcc80dde757b506d5c8b4` | Existing pattern for idempotency and duplicate-processing regression tests |
| `tests/database/15_event_bus_concurrent_dispatch.sh` | `b687083809541da20d70483c6e026f2f2063a6b6` | Existing pattern for true overlapping independent PostgreSQL sessions |

The current function normalizes the source type and reference, checks for an existing journal entry, inserts the header and lines in one function transaction, and catches a unique violation to return the already-created entry. A unique index on `(business_id, source_type, reference)` where reference is not null provides the database-level uniqueness boundary.

## 3. Source-level findings (not runtime-confirmed)

### Finding A — key reuse is not bound to request content

The function returns the existing journal-entry ID when the same business, source type and reference are found. The inspected implementation does not persist or compare a canonical request fingerprint for the entry date, currency, description, source ID and journal lines.

**Potential consequence:** a retry using the same key but a different balanced set of lines may receive the old journal ID without an explicit conflict response. The ledger is not duplicated, but the caller may believe its changed payload was accepted.

**Status:** SOURCE-OBSERVED · RUNTIME UNVERIFIED · impact depends on caller contract and intended idempotency semantics.

### Finding B — fiscal-period check precedes idempotency lookup

The function checks whether the requested entry date belongs to a closed fiscal period before looking up the existing idempotency reference.

**Potential consequence:** a replay of a previously successful request may be rejected after the period closes, rather than returning the prior result. This may be intentional fail-closed behavior, but it should be explicitly decided and tested.

**Status:** SOURCE-OBSERVED · RUNTIME UNVERIFIED · product/accounting policy decision required.

### Positive property observed

The unique index and unique-violation recovery path are designed to prevent two concurrent requests with the same business/source/reference from creating two journal headers. The current source review alone does not prove the behavior under real overlapping sessions or the atomicity of header-plus-lines under failure.

**Status:** DESIGN OBSERVED · CONCURRENCY AND ATOMICITY UNVERIFIED.

## 4. Runtime experiment matrix

Run only on a disposable PostgreSQL database created from the exact candidate migration chain, with synthetic businesses, staff and accounts. Never run these experiments against production.

| Case | Setup | Expected contract to decide/prove |
|---|---|---|
| First post | Balanced two-line journal, new key | One posted header and its complete lines |
| Same-request replay | Repeat identical request/key | Same journal ID; no extra header or lines |
| Concurrent duplicate | Two independent sessions, same request/key, forced overlap | Both return same ID; exactly one header and one complete line set |
| Conflicting key reuse | Same key, altered amount/account/date/currency | Explicit conflict OR documented identical-result behavior; never silently imply changed payload was applied |
| Failure atomicity | Force line insertion to fail after header insert | No partial posted journal remains |
| Closed-period replay | Post while open, close period, replay same request/key | Explicit policy: return existing committed result or reject; behavior must be deliberate and documented |
| Cross-tenant caller | Tenant A identity supplies tenant B business/account | Denied; no journal header or lines created |
| Negative control | Temporarily remove/disable uniqueness protection in disposable test DB | Concurrent duplicate test must fail for duplicate posting |

For every case capture: exact migration SHA set, PostgreSQL version, commands, session identities, raw output, resulting row counts and journal IDs. Verify total debits equal total credits and every header has the expected complete line set.

## 5. Experiment implementation requirements

- Use deterministic synthetic IDs and real fixture rows, not random IDs that can trigger a not-found path.
- Use two independent PostgreSQL connections for concurrency; a single transaction or sequential calls do not prove a race is closed.
- Use a deliberate delay/barrier to force overlap rather than timing luck.
- Keep fixture setup and cleanup scoped to dedicated test business IDs.
- Run the negative control in a disposable database copy and restore the original function/index afterward.
- Assert both positive authorized posting and denied cross-tenant posting.
- Do not rewrite historical migrations. Any eventual production fix must be a new forward migration with matching source tests and a documented rollback/recovery strategy.
- Do not touch payment provider flows; payment verification remains a separate final release gate.

## 6. Current result and limitations

- Source review: **COMPLETE** for the four files listed above.
- Runtime experiment: **NOT RUN**. No PostgreSQL runtime is connected in this work session.
- Concurrency proof: **NOT RUN**.
- Negative control: **NOT RUN**.
- Production inspection or mutation: **NOT PERFORMED**.
- No defect is being claimed as confirmed from source inspection alone.
- No migration or application behavior has been changed in this increment.

## 7. Next acceptance milestone

Implement the disposable PostgreSQL test harness for the matrix above, wire it into the existing database verification lane, execute it against PostgreSQL 15 and 17, and preserve raw evidence. Only after the tests establish the actual contract should the team decide whether a new forward migration is justified.
