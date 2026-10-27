# Developer 3 — CORRECTION: the chain does NOT repair the 3 signature drifts

Supersedes the claim in `APP_RELIABILITY_RPC_AND_PRIVACY_AUDIT_2026-10-26.md`
that "applying the chain repairs all three". **That claim was wrong.** It was
reached by reading the migration text. Rehearsal on a disposable postgres:15
disproves it, which is precisely why the decision was right to require rehearsal
rather than accept an audit of the current state.

## What I claimed, and why it was wrong

I read `CREATE OR REPLACE FUNCTION <canonical signature>` and concluded the chain
repairs the drift. I missed that `CREATE OR REPLACE` cannot replace across
identity arguments: when the signature changes, it **ADDS an overload**. A
`DROP FUNCTION` is what removes the old one — and I checked that DROPs *existed*
without checking that they name the signature that is actually live.

## The defect: every DROP targets a signature that does not exist

| Migration | DROP targets | Live signature is | Result |
| --- | --- | --- | --- |
| `zzzaaa_demand_capture.sql:329` | `transition_demand(text, uuid, text, uuid, text)` (5-arg) | `transition_demand(uuid,text,text)` | no-op → stale survives |
| `zzzaaa_demand_capture.sql:470` | `demand_funnel(uuid, timestamptz, timestamptz)` | `demand_funnel()` | no-op → stale survives |
| `20260825201000_step_up_human_decisions.sql:12` | *(no DROP at all)* | `decide_human_decision(uuid,text,text)` | stale survives |

Rehearsal output, applying the canonical definitions onto the reproduced live
shapes:

```
psql: NOTICE:  function transition_demand(text,uuid,text,uuid,text) does not exist, skipping
psql: NOTICE:  function demand_funnel(uuid,timestamptz,timestamptz) does not exist, skipping

AFTER applying the canonical migrations: how many overloads remain?
  decide_human_decision | 2
  demand_funnel         | 2
  transition_demand     | 2
```

All three end up with **two overloads**, not one. The DROPs silently no-op.

## What actually happens to the frontend calls (measured, not reasoned)

| Frontend call | Result |
| --- | --- |
| `transition_demand(p_entity, p_entity_id, p_to_status, p_lost_reason)` — 4 named | **works** (unambiguous) |
| `demand_funnel(p_business)` — 1 named | **works** (unambiguous) |
| `decide_human_decision(…, p_step_up)` — 4 named | **works** (unambiguous) |
| `decide_human_decision(3 args)` — **control** | **ERROR: is not unique / Could not choose a best candidate function** |

So today's call sites keep working. The hazard is **latent, not active**, and it
is narrower than I first implied: because `p_reason` and `p_step_up` carry
DEFAULTs, any call that omits them matches both candidates and fails. The
frontend happens to always pass the full set — that is what saves it, not the
chain.

## Authorization: no bypass

I checked whether the surviving stale bodies are guarded, because an unguarded
stale overload would be a real vulnerability:

```
LIVE transition_demand(uuid,text,text)  membership guard (get_current_staff): True
LIVE demand_funnel()                    membership guard (get_current_staff): True
```

Both stale bodies carry the membership guard. No authorization bypass.

## Why this still must be fixed

1. **The closure migration is built on the wrong premise.**
   `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql` documents
   `transition_demand`'s overloads as "BOTH intentional" and deliberately leaves
   them. On the live database one of those two is a stale definition that the
   chain failed to remove, not an intentional overload. The closure therefore
   cannot be trusted to have closed this class.
2. **The ambiguity is one call away.** Any future call that omits a defaulted
   argument fails at runtime with "is not unique". The guard is that current call
   sites happen to pass everything.
3. **Two live overloads with different parameter names for the same operation is
   two representations of one fact** — the exact duplication the constitution
   forbids.

## Recommended repair (NOT applied — Developer 2 / database scope)

Signature-scoped DROPs naming the signatures that are actually live, placed after
the canonical definitions so the function is never absent:

```sql
-- transition_demand: remove the stale 3-arg that the chain failed to drop
drop function if exists public.transition_demand(uuid, text, text);
-- demand_funnel: remove the stale 0-arg
drop function if exists public.demand_funnel();
-- decide_human_decision: remove the stale 3-arg (no DROP existed before)
drop function if exists public.decide_human_decision(uuid, text, text);
```

Each must be conditional on the canonical signature existing, so an out-of-order
apply cannot leave the database with no function at all. I have not written this
migration or applied anything.

## Lesson

**"The migration defines the right thing" is not "the migration produces the
right state."** `CREATE OR REPLACE FUNCTION` across a signature change ADDS an
overload; only a DROP with the *exact* identity arguments removes the old one.
Verify a DROP by its identity arguments against `pg_proc`, never by its
existence. The rehearsal took minutes and overturned a confident reading of the
migration text — the decision to require it was correct.

## Status

| Item | Status |
| --- | --- |
| Prior claim "chain repairs all 3 drifts" | **RETRACTED** — disproven by rehearsal |
| Frontend calls today | **PASS** — all unambiguous |
| Stale overloads removed by the chain | **FAIL** — 0 of 3 |
| Authorization bypass via stale bodies | **PASS** — both guarded |
| Closure migration premise | **FAIL** — treats a stale overload as intentional |
| Repair migration | **NOT WRITTEN** — Developer 2 scope |
| Behavioural journey audit | **BLOCKED** — needs candidate + migrated DB |

Environment: rehearsal on a disposable postgres:15; live probes read-only.
No production write, migration, deploy, merge, or billing change.
Ads Gate **NO-GO**; production freeze intact.
