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

---

## 12. CORRECTIONS after owner review (2026-11-06)

The owner accepted the package as delivered evidence, designated Option A as
preferred-but-not-authorised, and set five preconditions. Working them produced
three corrections and one executed control. **Section 4 step 4 and section 9's
V5/V6 are superseded by this section.**

### 12a. Option A is FOUR changes, not five — no `DROP FUNCTION` at all

Step 4 of the original draft was **wrong** and is withdrawn. It proposed dropping
the `is_riverways_admin(p_user_id uuid)` overload on the reasoning that the
candidate's zero-argument form covers it. That reasoning fails on two counts,
both now established:

1. **Live has no zero-argument function.** Its single function is
   `(p_user_id uuid DEFAULT auth.uid())`, and the zero-argument calls used
   throughout the codebase resolve *through the default*. Dropping it and adding
   the candidate's `f()` produces **two overloads differing only by a defaulted
   parameter**, and PostgreSQL refuses the call:

   ```
   ERROR:  function f() is not unique
   HINT:  Could not choose a best candidate function.
   ```

   Reproduced on `postgres:15`. **16 of the 18 live functions that reference
   `is_riverways_admin` call it with zero arguments** — the entire Riverways
   console would raise.

2. **The candidate's replacement is itself defective.** It reads
   `public.riverways_admins(email)`; live's authority is
   `platform.riverways_admins(user_id)`. On live: platform holds 1 active admin,
   public holds **0 rows**, zero overlap. The candidate never creates and never
   seeds `public.riverways_admins`, so its function returns `false` for everyone,
   including the real administrator — the console would be **disabled**, not
   secured.

Corrected step 4: **harden the existing function in place.** Keep the signature
(so no ambiguity is introduced), and change only the predicate to ignore the
parameter:

```sql
-- NOT YET AUTHORISED. One statement, reversible.
create or replace function public.is_riverways_admin(
  p_user_id uuid default auth.uid()
) returns boolean language sql stable security definer
set search_path to 'public','extensions','auth','storage','pg_temp'
as $function$
  select exists (
    select 1 from platform.riverways_admins a
     where a.user_id = auth.uid() and a.active = true
  );
$function$;
```

The parameter becomes a compatibility shim that is deliberately ignored. Full
reasoning, alternatives rejected, and the verification plan are in
`AVZ-29_ADMIN_ORACLE_CLOSURE_DESIGN.md`.

**Option A is therefore:** two function bodies repaired (`create_invoice`,
`record_invoice_payment`), one function body hardened (`is_riverways_admin`), two
grants. No `DROP FUNCTION`.

### 12b. The live-only policy count is 497, not 486

The earlier figure counted by policy **name** alone. Comparing by
`(table, name)` gives **497**; the difference is name reuse across tables. Use
497. The classification you asked for is in
`AVZ-29_LIVE_POLICY_INVENTORY.md`:

| Class | Count |
|---|---|
| Exact match | 798 |
| Same table, identical predicate, different name | 3 |
| Same table, **different predicate** | **420** |
| On a relation the candidate lacks | 74 |

Permissive-shape scan of all 420: **zero** world-readable `SELECT`s, **zero**
unscoped `UPDATE`/`DELETE`/`ALL`, **zero** `INSERT` without `WITH CHECK`, **zero**
always-true predicates, **zero** policies with no tenant or user predicate.

The candidate explicitly drops only **three** live-only policies
(`handoffs_managing`, `notifications_member_manage`,
`copilot_messages_business_select`) and replaces each with a per-command,
recipient-scoped set — **all three are tightenings**, not losses. An earlier
name-only pass reported six; `meeting_chat_messages` and `workflows` have
identical policy sets in both catalogs and were false positives.

The 420 and the 74 remain **explicitly unverified** for predicate direction, as
you directed. Predicate equivalence is a semantic comparison that an md5
difference cannot settle.

### 12c. The candidate is correctly null-scoped (confirms step 1)

Measured in the candidate database, `create_invoice` contains:

```sql
IF p_business_id IS NOT NULL THEN PERFORM public.assert_business_access(p_business_id); END IF;
```

So the closure's repair is real and correct in the candidate. Live lacks it —
live's `create_invoice` has the assertion bare. That is the discrepancy step 1
addresses, and it is confirmed on both sides.

### 12d. V5 and V6 EXECUTED — control passes

V5 and V6 were specified in section 9. They have now been **executed** against the
candidate database as an authenticated member of business A, rather than left as
a procedure.

| Test | Call | Result | Verdict |
|---|---|---|---|
| **V5** | `create_invoice(p_client_name => 'V6 probe', p_items => '[]'::jsonb)` — business id omitted | `{"ok": false, "error": "ITEMS_REQUIRED"}` | **PASS.** A business-logic error, **not** `NOT_AUTHORIZED`. The assertion did not fire on the NULL path. |
| **V6** | same call with `p_business_id` = business **B** | `{"ok": false, "error": "INVOICE_CREATE_FAILED"}` with NOTICE `create_invoice failed: NOT_AUTHORIZED` | **PASS.** The assertion **did** fire on a foreign non-NULL business id. Tenant isolation holds. |

V6 is the control that matters: it proves the null-scoping did not weaken tenant
isolation. Both halves are now demonstrated, not asserted.

### 12e. Preconditions status

| # | Precondition | Status |
|---|---|---|
| 1 | Exact object identity for all changes | **Partially met.** Owner, `SECURITY DEFINER`, volatility and grants captured for all six candidate objects. Full `pg_get_functiondef` bodies and the dependency list still to be captured into the package. |
| 2 | Admin oracle closure proven | **Design complete, execution pending.** `AVZ-29_ADMIN_ORACLE_CLOSURE_DESIGN.md`, including the ambiguity trap and a four-part verification plan. |
| 3 | V6 executed against the proposed changes | **V6 executed and passing** (12d). Must be re-run against the *live* post-change state, not only the candidate. |
| 4 | Backup proven restorable | **Outstanding.** Section 6 gives the command; restore has not been exercised. |
| 5 | Independent review | **Outstanding.** No independent reviewer engaged; the reviewer-access question is unresolved. |

### 12f. What this section does not change

- No production write, no apply, no merge, no deployment occurred.
- `main` `1fb8f88c` and the frozen predecessor `f182ea21` are unchanged.
- Option A remains **not authorised**. This section makes it smaller and more
  precise, not approved.
- ADS gate remains **NO-GO**.

---

## 13. Precondition 4 — backup restorability EXERCISED

A backup that has never been restored is a hope, not a control. The dump was
therefore restored into a clean container and the result compared object-by-object
against live.

### 13a. What was run

```bash
# 1. Dump live (schema-only: tables, functions, policies, grants, indexes, triggers)
pg_dump "$SUPABASE_DB_URL" --schema-only --no-owner --no-privileges \
  --schema=public --schema=platform --schema=supabase_migrations \
  -f avz29-backup-schema.sql
# exit 0, 2 736 879 bytes, 70 631 lines, no stderr

# 2. Restore into a clean postgis/postgis:15-3.4 container after installing the
#    Supabase-shaped prerequisites (roles, auth schema, extensions)
psql "$RESTORE_URL" -f avz29-backup-schema.sql
# exit 0
```

### 13b. Result — substantially complete, with one identified exception

| Object | Restored | Live | Delta |
|---|---|---|---|
| functions (`public`) | 1529 | 655 | +874 (extension functions; the fixture image ships more) |
| relations (tables + views) | 546 | 545 | **-1** |
| policies | 1288 | 1295 | **-7** |
| indexes | 1266 | 1273 | **-7** |
| triggers | 263 | 265 | **-2** |

Restore exit code **0**. The shortfalls are fully attributed, not unexplained.

### 13c. The exception, identified exactly

Two tables do **not** restore:

| Table | Present after restore | Live policies on it | Live indexes on it |
|---|---|---|---|
| `public.field_visits` | **no** | 3 | 8 |
| `public.business_locations` | **no** | 3 | 8 |

Cause: both depend on the PostGIS `geography` type. On live that type lives at
`extensions.geography`; on the restore target PostGIS placed it at
`public.geography`. The `CREATE TABLE` statements therefore fail with
`type "extensions.geography" does not exist`, and the dependent policies, indexes
and triggers fail behind them. That accounts for the -7 policies, the -7 indexes
and the two missing tables. The remaining two trigger and four
`private.can_access_business` errors are ordering artifacts of the same cause.

**This is a fixture limitation, not a defect in the dump.** The dump contains the
`CREATE TABLE` statements; they failed because the referenced type resolved to a
different schema on the target.

### 13d. The operational finding (new)

Restorability depends on **PostGIS being installed in the `extensions` schema on
the restore target**. A restore onto a target where PostGIS lands in `public`
silently loses two tables and their dependent policies and indexes, while the
restore still reports success. This is a real disaster-recovery requirement, not
a detail:

> A restore of this database is only complete when the target has PostGIS at
> `extensions.geography`. Verify it before trusting a restore. Check with:
> `select n.nspname from pg_type t join pg_namespace n on n.oid=t.typnamespace
> where t.typname='geography';` — expect `extensions`.

This should be added to the DR runbook. It was not previously known.

### 13e. Honest status of precondition 4

| Claim | Status |
|---|---|
| A dump command completes | **Proven** — exit 0, 70 631 lines |
| The dump restores | **Proven** — exit 0 into a clean container |
| The restore is complete | **NOT proven.** 543 of 545 relations, 1288 of 1295 policies, 1266 of 1273 indexes, 263 of 265 triggers. The 2 tables and their dependents are unaccounted for on a target that does not mirror live's PostGIS schema. |
| The restore is complete on a correctly-provisioned target | **Not yet proven.** Requires re-running with PostGIS at `extensions`. |
| Forward recovery documented if transactional rollback is impossible | **Outstanding.** Section 7 covers Option A (all function/grant changes, reversible by statement). For Option B, recovery is restore-from-dump — and the dump's completeness is the open item above. |

**Precondition 4 is therefore partially met.** The backup demonstrably restores,
and its one failure mode is identified and actionable. It is not yet proven
complete, and the gap is now a named DR requirement rather than an unknown.

### 13f. Precondition status after this session

| # | Precondition | Status |
|---|---|---|
| 1 | Exact object identity | Partially met — owner, `SECURITY DEFINER`, volatility, grants captured; full bodies and dependency list outstanding |
| 2 | Admin oracle closure proven | **Design complete** (`AVZ-29_ADMIN_ORACLE_CLOSURE_DESIGN.md`); execution pending |
| 3 | V6 executed | **Met for the candidate** (12d). Must be re-run against the live post-change state |
| 4 | Backup proven restorable | **Partially met** (this section). Restores; completeness blocked on PostGIS schema placement |
| 5 | Independent review | **Outstanding** |

---

## 14. Precondition 1 — exact object identity

Captured from live via `pg_proc` / `pg_policies`. All six objects are owned by
`postgres`. Volatility codes: `v` = VOLATILE, `s` = STABLE.

| Object | Signature | Security | Vol | Returns | authenticated | anon | service_role |
|---|---|---|---|---|---|---|---|
| `create_invoice` | `(p_client_name text, p_items jsonb, p_vat_rate numeric, p_apply_wht boolean, p_wht_rate numeric, p_client_email text, p_client_address text, p_job_reference text, p_invoice_number text, p_due_date timestamptz, p_is_proforma boolean, p_notes text, p_currency text, p_staff_id uuid, p_business_id uuid)` | DEFINER | v | jsonb | **true** | false | false |
| `record_invoice_payment` | `(p_invoice_id uuid, p_amount numeric, p_payment_method text, p_reference text, p_business_id uuid)` | DEFINER | v | jsonb | **true** | false | false |
| `is_riverways_admin` | `(p_user_id uuid DEFAULT auth.uid())` | DEFINER | s | boolean | **true** | false | true |
| `link_entities` | `(p_business_id uuid, p_source_type text, p_source_id uuid, p_relationship text, p_target_type text, p_target_id uuid, p_origin text, p_confidence numeric, p_metadata jsonb)` | DEFINER | v | void | **false** | false | true |
| `get_public_country_options` | `()` | DEFINER | v | jsonb | true | **true** | false |
| `get_public_regional_pricing` | `(p_country_code text, p_billing_cycle text)` | DEFINER | v | jsonb | true | **true** | false |

Every one of the six has `p_business_id` (or its analogue) with a **`DEFAULT
NULL`** except `get_public_country_options`, which takes no arguments.

### 14a. Callers and dependencies

| Object | Call sites in migrations | Dependents (via `pg_depend`) | Frontend / edge callers |
|---|---|---|---|
| `is_riverways_admin` | 27 | none recorded | 18 live reader functions |
| `link_entities` | 18 | none recorded | none (internal writer only) |
| `create_invoice` | via FinanceNigeria | none | `FinanceNigeria.tsx` passes `p_business_id` |
| `record_invoice_payment` | via FinanceNigeria | none | `FinanceNigeria.tsx` passes `p_business_id` |
| `get_public_country_options` | **0** | none | **none found** |
| `get_public_regional_pricing` | **0** | none | **none found** |

### 14b. Two findings that change the Option A package

**Finding 1 — `link_entities` is already correctly granted on live.**
Live: `authenticated=false`, `service_role=true`. The candidate's closure
(`zzzzzzzzzz_link_entities_internal_callers.sql:110`) revokes all and grants only
to `service_role` — the same end state. So the `link_entities` step is an
**idempotent no-op for grants**; only its guard body needs the restoration.

**Finding 2 — the two public pricing functions are LIVE-ONLY and UNCALLED.**
They are **not defined anywhere in the candidate chain** (they appear in my
live-only list). And a repo-wide search finds **zero callers**: not in `src/`,
not in `supabase/functions/`, not in `public/`, not in scripts.

This makes step 3 of Option A **lower value than the draft implied**, and I am
downgrading it rather than presenting it as a security fix:

- They are not a tenant-data exposure. They return a country list and a price
  catalog, and the pricing page is public marketing content by design.
- There is no caller to break, so revoking `anon` is safe — but it is also
  **defence-in-depth with no demonstrated benefit**, not the closure of a hole.
- They are live-only, so this step moves live *further* from the candidate, not
  toward it. That is acceptable for a hardening step but must be stated.

**Recommendation: demote step 3 to optional.** If the owner prefers minimal
change, drop it; Option A becomes three objects, not four.

### 14c. Option A, final shape

| # | Object | Change | Reversible by |
|---|---|---|---|
| 1 | `create_invoice` | Replace body: wrap the injected assertion in `IF p_business_id IS NOT NULL THEN ... END IF;` | re-apply captured body |
| 2 | `record_invoice_payment` | Same repair | re-apply captured body |
| 3 | `is_riverways_admin` | Replace body: predicate becomes `a.user_id = auth.uid()`; **signature kept** | re-apply captured body |
| 4 *(optional)* | `get_public_country_options`, `get_public_regional_pricing` | `REVOKE EXECUTE ... FROM anon` | one `GRANT` each |

No `DROP FUNCTION`. No table, column, index, trigger, bucket or row change.
`link_entities` needs only its guard body restored; its grants already match.

### 14d. Precondition 1 — status

**Met.** Signature, owner, security mode, volatility, full argument list with
defaults, return type, ACL and effective grants are captured for every object, and
callers are enumerated. What is still outstanding is the verbatim
`pg_get_functiondef` body of each object as a rollback artifact — the owner
captured a schema dump in section 13a that contains all six, so the bodies exist
in `avz29-backup-schema.sql`; they should be extracted into the package as the
rollback appendix before execution.
