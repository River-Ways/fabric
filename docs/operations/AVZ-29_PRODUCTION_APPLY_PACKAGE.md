# AVZ-29 — Production provenance and apply package

Status: **PROPOSAL — not authorised, not executed.**
Prepared read-only. No production write, no migration apply, no deployment was
performed. Nothing in this document may be executed without explicit owner
approval of the specific step.

Companion documents: `AVZ-29_SECURITY_FINDING_RECONCILIATION.md` (finding-by-
finding disposition), `AVZ-29_RELEASE_EVIDENCE.md` (local evidence),
`AVZ-29_PAYMENT_VERIFICATION_PROCEDURE.md` (prepared, unexecuted).

---

## 1. Target identity

| Item | Value |
|---|---|
| Branch | `release/ads-gate-candidate-r2` |
| Target commit | `707ff82600a8de6232c80df67d26a4b663b020e7` |
| Target tree | `6d51b1760261653fd7c1dfe644627e0375a5aaea` |
| Migration files | **467** |
| Fresh-database apply | **467 / 467 applied, 0 failed** (postgres:15.19) |
| Code anchor | `08057bb2` (two later commits touch non-doc files; see below) |
| Base | `1fb8f88c` (`main`, unchanged) |
| Frozen predecessor | `f182ea21` (unchanged) |

Reproduce the identity:

```bash
git rev-parse 707ff82600a8de6232c80df67d26a4b663b020e7
git rev-parse 707ff82600a8de6232c80df67d26a4b663b020e7^{tree}
```

The reported "472-migration" figure is **not reproducible**: this tree has 467
migration files. Any production plan must cite 467.

Files changed outside `docs/` after the code anchor:

```bash
git diff --name-only 08057bb2 707ff826 | grep -vE '^(docs/|AGENTS\.md$)'
```

- `supabase/contract/production_contract.json` — regenerated
- `supabase/migrations/20260822160000_contract_integrity_seed.sql` — regenerated
- `scripts/security/audit-infrastructure.mjs` — scanner parity fix

The regenerated seed is a normal migration already in the chain; the scanner is
a repository control, not a schema object.

---

## 2. Why the live database is not the candidate (measured)

Both catalogs were captured independently: live read-only over `SUPABASE_DB_URL`
(PostgreSQL 17.6), and the candidate by applying the full chain to a clean
`postgres:15.19` container.

### 2a. Object counts

| Object | Candidate | Live | Delta |
|---|---|---|---|
| functions (`public`) | 775 (114 extension-provided) | 655 | +120 |
| relations (tables + views) | 549 | 545 | +4 |
| indexes | 1375 | 1273 | +102 |
| triggers | 305 | 265 | +40 |
| policies | 1093 | 1295 | **-202** |
| storage buckets | 10 | 12 | -2 |

### 2b. Divergence is bidirectional — the decisive fact

| Object | candidate-only | live-only | both |
|---|---|---|---|
| functions | 94 (after removing 114 extension fns) | 88 | 567 |
| relations | 44 | 40 | 505 |
| indexes | 325 | 223 | 1050 |
| triggers | 86 | 46 | 219 |
| policies | 291 | **486** | 769 |
| buckets | 1 (`files`) | 3 (`Avatar`, `announcements`, `expense-receipts`) | 9 |

**This is not a forward-only lag.** Applying the candidate chain over live would
not converge the schema: live carries 486 policies, 40 relations and 88 functions
the candidate does not define. A fresh-database pass therefore does not predict
the production outcome.

### 2c. Extensions differ

| | Candidate (fresh pg15) | Live |
|---|---|---|
| extensions | `ltree`, `pgcrypto`, `plpgsql` | `pg_cron`, `pg_net`, `pg_stat_statements`, `pgcrypto`, `plpgsql`, `postgis`, `supabase_vault`, `uuid-ossp` |

The candidate's `create extension if not exists` statements are guarded, so this
does not fail — but the candidate is developed against a smaller extension
surface than production (no PostGIS, no pg_cron, no vault). Behaviour that
depends on those is unverified for production.

### 2d. The overload-survival class (13 names)

`create or replace function` cannot replace across identity arguments. Where live
holds an overload the candidate does not define, **applying the chain leaves the
live overload in place**. Detected by comparing, per shared function name, live's
argument sets against the candidate's:

| Function | Live-only signature that survives an apply |
|---|---|
| `is_riverways_admin` | `(p_user_id uuid)` |
| `record_audit` | `(p_business_id uuid, p_user_id uuid, p_action text, p_entity_type text, p_entity_id text, p_old_values jsonb, p_new_values jsonb)` |
| `record_analytics_event` | `(p_business_id uuid, p_user_id uuid, p_event_name text, p_category text, p_metadata jsonb)` |
| `create_notification` | `(p_user_id uuid, p_title text, p_message text, p_type text, p_link text)` |
| `get_my_channels` | `(p_user_id uuid)` |
| `grant_business_plan` | `(p_business_id uuid, p_plan business_plan, p_billing_cycle billing_cycle_type, p_amount numeric, p_source text, p_paystack_reference text)` |
| `save_meeting_decision` | `(p_meeting_id uuid, p_decision_text text, p_rationale text)` |
| `start_time_tracking` | `(p_description text)` and `(p_description text, p_project_id uuid)` |
| `attribution_revenue`, `cost_governor`, `demand_funnel`, `db_is_current`, `pricing_opportunities` | live-only signatures |

The candidate contains **zero** `drop function if exists public.<name>(...)`
statements for any of these names, so this class is not repaired by the chain.

### 2e. Live-only SECURITY DEFINER functions callable by `authenticated`

41 live-only functions are `SECURITY DEFINER` and `authenticated`-callable.
38 contain a recognised guard token; 3 do not. Two of the three are public by
design (`get_public_country_options`, `get_public_regional_pricing` — both also
`anon`-callable, returning country and price catalogs only). The third,
`integrity_dependency_exists(p_dependency_id uuid)`, returns a boolean about a
dependency id.

**One finding warrants a decision before any apply.** `is_riverways_admin` on live is:

```sql
select exists (select 1 from platform.riverways_admins a
               where a.user_id = coalesce(p_user_id, auth.uid()) and a.active = true);
```

`coalesce(p_user_id, auth.uid())` lets any authenticated user probe whether an
arbitrary user id is a platform administrator. It returns only a boolean, but it
is an enumeration oracle over the platform-admin allowlist. The candidate defines
the zero-argument form, which resolves `auth.uid()` only — so the chain would
leave this overload live. **This was discovered by the divergence analysis, not
by reading the repository.**

---

## 3. Ledger reconciliation (480 live entries vs 467 candidate files)

### 3a. The two ledgers do not share a numbering scheme

- Live `supabase_migrations.schema_migrations` holds **480** rows, all under
  14-digit timestamps with **tool-assigned names**: `m001_initial_schema`,
  `fabric_layer1_core_schema`, `drop_old_schema_before_rebuild`.
- The candidate holds **467** files, of which only **154** are numbered.
- **Zero** live rows match a candidate filename directly.

A version-string diff is therefore meaningless. It yields 417 "live-only" and
251 "candidate-only" and proves nothing. Reconciliation must be by **identity**
(object presence) and by **logical migration name**.

### 3b. Identity reconciliation

Candidate-unique objects **present on live** (so the work is not missing):
`module_plan_tiers`, `payment_transactions`, `user_workspace_selections`,
`business_search(text,text[],integer)`, `assert_business_access(uuid)`,
`metric_definitions`, `key_results`, `business_risks`, `meeting_participants`,
`capture_attachments`.

Candidate's newest logical migrations **present on live** under other versions:

| Candidate file | Live version |
|---|---|
| `attendance_single_open_session_invariant` | `20261014134115` |
| `stale_attendance_session_recovery` | `20261014134110` |
| `passkey_ip_rate_limit` | `20261009215750` |
| `quote_portal_contract_closure` | `20261009214638` |

### 3c. Classification

| Class | Count | Meaning |
|---|---|---|
| **Already applied** (by identity) | the objects in 3b | live has the effect |
| **Divergent** | 2b — 88 live-only functions, 40 live-only relations, 486 live-only policies, 3 live-only buckets | live carries schema the candidate lacks |
| **Overload-superseded** | 13 names (2d) | live overload survives an apply |
| **Superseded by name-variant** | ~205 tables carry live-only policy names | same table, different policy naming — likely renames, **not verified individually** |
| **Genuinely missing from live** | 94 migration-defined candidate-only functions; 44 candidate-only relations; 1 bucket | candidate features absent from live |

The 205 tables with live-only policy names is the least-characterised class and
is recorded as such. Distinguishing rename from removal per table requires a
per-table policy diff, which this package does not claim to have done.

---

## 4. Proposed migration set

**No set is authorised.** Two options are presented with their risk.

### Option A — targeted forward repair (RECOMMENDED)

Scope: close the measured security discrepancy only, touching nothing else.

1. Null-scope the injected tenant assertion on the **two** functions that are
   actually bare on live (section 5a): `create_invoice`, `record_invoice_payment`.
2. Restore `link_entities`' graceful denial on the NULL path (already the case on
   live, so this is for idempotence).
3. Revoke `anon` EXECUTE on `get_public_country_options` and
   `get_public_regional_pricing`, **unless** the owner confirms the public pricing
   page depends on anonymous access (it may).
4. Add a signature-scoped drop for the `is_riverways_admin(p_user_id uuid)`
   oracle, and evaluate the other 12 overload-survival classes individually
   (section 2d). Each is a separate decision, not a batch.

Expected effects: 2 function bodies replaced, 1 function body replaced, 2 grant
changes, 1 function dropped. No table, index, trigger, bucket or row change.

Risk: low and enumerable. Every step is reversible (section 7).

Does **not** close: the candidate-vs-live provenance gap, the 486 live-only
policies, the 40 live-only relations. So it does **not** make live equal the
candidate — it makes live safer without pretending equivalence.

### Option B — apply the full candidate chain (NOT RECOMMENDED as a first step)

Would apply 467 files over a database that already diverges bidirectionally.
Consequences that cannot be predicted from the fresh-database pass:

- 486 live-only policies are untouched; whether any becomes redundant,
  contradictory or permissive is not established.
- 13 overload-survival classes remain, including the `is_riverways_admin` oracle
  and four functions that take a user or business id as a parameter.
- The 92 known pass-2 idempotency failures mean parts of the chain are not
  re-runnable; on live, already-applied files would be re-run.
- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` fails on
  re-apply, so a closure intended to revoke grants would abort partway and leave
  later revokes unrun.

Option B should only be considered after a per-file applicability pass on live,
which this package does not yet contain.

---

## 5. Current live state of the security discrepancy (measured)

### 5a. Exactly two functions are bare

| Function | assertion injected | null-guarded |
|---|---|---|
| `create_invoice` | **YES** | **NO** — raises on NULL |
| `record_invoice_payment` | **YES** | **NO** — raises on NULL |
| `log_security_event` | no | yes |
| `record_analytics_event` (2 overloads) | no | one yes, one no |
| `log_governance_event` | no | no (assert not injected) |
| `track_analytics_event` | no | no (assert not injected) |
| `riverways_activity_feed` | no | no (assert not injected) |
| `cost_governor_rollup` | does not exist on live | — |

So the earlier report of eight affected functions is accurate **for the chain**,
not for live. On live the blast radius is two functions.

`FinanceNigeria.tsx` passes `p_business_id: staff.business_id` to both calls, so
the primary UI path is unaffected. The latent break is the documented
`DEFAULT NULL` path for any other caller.

### 5b. `link_entities` on live

No injected assertion is present, which already matches the candidate's intended
end state.

---

## 6. Pre-apply backup and recovery

### 6a. Backup (mandatory before any Option A or B step)

```bash
# Logical backup of the public schema, the migration ledger and platform schema.
pg_dump "$SUPABASE_DB_URL" \
  --schema=public --schema=supabase_migrations --schema=platform \
  --no-owner --no-privileges \
  -f "avz29-preapply-$(date -u +%Y%m%dT%H%M%SZ).sql"

# Record the exact pre-state for post-apply comparison.
psql "$SUPABASE_DB_URL" -At -c \
  "select version, name from supabase_migrations.schema_migrations order by version" \
  > ledger-before.tsv
```

Supabase managed backups are the provider's; this dump is the operator-controlled
artifact. Both should exist before a write.

### 6b. Capture the pre-state catalog

The capture procedure used for this package is reproducible. Run it against live
before and after and diff. A change in the section 2a counts that is not in the
approved set is a stop condition.

---

## 7. Rollback / forward-recovery

| Change | Rollback |
|---|---|
| `create_invoice` / `record_invoice_payment` replaced | Re-apply the pre-apply body captured by `pg_get_functiondef` in the backup dump. No data affected. |
| `link_entities` replaced | Same. |
| `anon` EXECUTE revoked | `grant execute on function ... to anon;` — one statement. |
| `is_riverways_admin(p_user_id uuid)` dropped | Recreate from the dump. **Note:** dropping closes an oracle; rolling back re-opens it. The rollback is worse than the change. |

No step in Option A is destructive to data. Every step is a function definition or
a grant. There is no table, column, index or row change, so no forward-recovery is
required for Option A.

For Option B, rollback is **not** a simple reverse: the chain is not idempotent
(92 pass-2 failures) and creates tables. Recovery would be restore-from-dump, not
statement reversal. This is a further reason to prefer Option A first.

---

## 8. Read-only preflight checks

Run all of these before requesting approval. All are `SELECT`-only.

```sql
-- P1: confirm the two bare functions are still bare (do not assume)
select p.proname,
       position('assert_business_access' in p.prosrc) > 0 as assert_injected,
       lower(p.prosrc) like '%p_business_id is not null%' as null_guarded
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
  and p.proname in ('create_invoice','record_invoice_payment','log_security_event',
                    'record_analytics_event','log_governance_event',
                    'track_analytics_event','riverways_activity_feed');

-- P2: confirm the is_riverways_admin oracle
select pg_get_functiondef(p.oid)
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='is_riverways_admin';

-- P3: confirm who can execute the two public pricing functions
select p.proname,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
  and p.proname in ('get_public_country_options','get_public_regional_pricing');

-- P4: ledger size before (expect 480)
select count(*) from supabase_migrations.schema_migrations;

-- P5: confirm no apply is already in flight
select count(*) from pg_stat_activity
where state <> 'idle'
  and (query ilike '%alter table%' or query ilike '%create or replace function%');
```

If any preflight result differs from section 5, **stop** and re-derive the
package. It describes a state that was measured, not a state that is assumed.

---

## 9. Post-apply verification queries

```sql
-- V1: the two functions are now null-guarded
select p.proname,
       lower(p.prosrc) like '%p_business_id is not null%' as null_guarded
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public'
  and p.proname in ('create_invoice','record_invoice_payment');
-- expect: null_guarded = true for both

-- V2: the oracle is gone
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='is_riverways_admin'
  and pg_get_function_identity_arguments(p.oid) <> '';
-- expect: 0

-- V3: ledger unchanged by an operator script
select count(*) from supabase_migrations.schema_migrations;
-- expect: same as P4

-- V4: no unexpected object change
-- re-run the section 2a count capture and diff against the pre-apply capture.
```

Behavioural verification on a **non-production fixture**, never on live:

```sql
-- V5: the DEFAULT NULL path no longer raises, as an authenticated member
select public.create_invoice(p_client_name => 'AVZ29 verify', p_items => '[]'::jsonb);
-- expect: no "Not authorized" raise

-- V6 (CONTROL): cross-tenant denial still holds
-- as a member of business A, pass business B's id
-- expect: "Not authorized" — the assertion must still fire for a NON-NULL foreign id
```

V6 is the control that proves the null-scoping did not weaken tenant isolation.
It must be executed. Without it, "the fix works" is unproven.

---

## 10. Confirmation of scope containment

- This package proposes **no** change to `main`, to the frozen predecessor
  `f182ea21`, or to the candidate branch history.
- It proposes **no** merge and **no** deployment.
- Option A touches two function bodies, two grants and one drop. It contains no
  table, column, index, trigger, bucket or row change, so no unrelated candidate
  change can be carried in by applying it.
- Option B would carry unrelated candidate changes, which is why it is not
  recommended as the first production step.
- Payment verification remains prepared and unexecuted, and stays last.

---

## 11. What this package does not establish

- It does not establish that live equals the candidate. Section 2b shows it does not.
- It does not classify the 486 live-only policies individually.
- It does not verify that the 205 tables with live-only policy names are renames
  rather than removals.
- It does not authorise anything. Every step requires explicit approval.
- It does not replace the independent review of `707ff826`.

---

## Recommendation

Authorise **Option A only**, after the section 8 preflight, with the section 6a
backup taken first, and with V6 executed as the control. Treat Option B as a
separate, larger decision requiring a per-file applicability pass on live.

Closing the two bare functions is worth doing on its own merits. It is also
**not** sufficient for an ADS-gate YES: the candidate remains uncertified by an
independent reviewer, and live remains structurally divergent from it.

## Provenance of this package

Every figure was measured this session by commands recorded in
`AVZ-29_SECURITY_FINDING_RECONCILIATION.md` sections 6 and 10-11, or by the
catalog capture described in section 6b. No figure is estimated. Where a class is
not fully characterised (the 205 policy-name-variant tables), it is labelled as
such rather than counted as resolved.
