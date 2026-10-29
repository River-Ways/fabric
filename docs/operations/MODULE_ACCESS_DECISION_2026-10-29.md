# Module Access Decision — `can_access_module` contract

**Date:** 2026-10-29
**Status:** CANDIDATE REPAIRED AND REHEARSED. **NOT APPLIED.**
**Release posture:** NO-GO unchanged. Production freeze intact.
**Owner of the live apply:** Developer 2 (Database convergence).
**Evidence class:** live read-only probe + isolated postgres:15 rehearsal.

---

## 1. What was actually wrong

The live database and the committed migration chain disagreed about
`public.can_access_module`. Neither side was correct alone, and the disagreement
was invisible to every existing gate because both sides are individually valid
SQL.

### 1.1 Live behaviour (confirmed by read-only probe, not inferred)

Read directly from production on 2026-10-29 inside a read-only transaction:

```sql
CREATE OR REPLACE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business_id uuid; v_features jsonb; v_entitled boolean;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT business_id INTO v_business_id FROM public.get_current_staff() LIMIT 1;
  IF v_business_id IS NULL OR v_business_id IS DISTINCT FROM p_business_id THEN
    RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT features INTO v_features FROM public.business_entitlements
   WHERE business_id=v_business_id;
  v_entitled:=COALESCE((v_features->>p_module_key)::boolean,true);
  RETURN jsonb_build_object('can_access',v_entitled,'entitled',v_entitled,'ready',true);
END; $function$
```

Three defects in that body, each independently confirmed:

1. **Unknown module fails OPEN.** `COALESCE((v_features->>p_module_key)::boolean, true)`
   — a key absent from the entitlement map yields `true`. This directly violates
   Commercial Constitution rule 5, *"Unknown modules fail closed"*.
2. **The readiness gate is disabled.** `ready` is a hardcoded literal `true` and
   `module_status` is never read, so a module that is not production-verified
   still reports as ready.
3. **The entitlement map is empty in practice**, which makes defect 1 total
   rather than partial. Measured: all **39** `business_entitlements` rows have
   `features = '{}'` — `0` rows carry any feature key. So every key lookup misses
   and every module resolves to `true`.

### 1.2 Measured live consequence

Called as a real authenticated business owner, in a read-only transaction, with
`request.jwt.claims` set to that user:

| module key passed | live result |
|---|---|
| `crm` | `{can_access: true, entitled: true, ready: true}` |
| `finance` | `{can_access: true, entitled: true, ready: true}` |
| **`zzz_definitely_not_a_module`** | **`{can_access: true, entitled: true, ready: true}`** |
| `''` (empty string) | `{can_access: true, entitled: true, ready: true}` |

`list_accessible_modules` for the same business: **25 of 25 rows `can_access = true`**,
because it iterates a hardcoded 25-key array and assigns `ready := true`
unconditionally.

So the live gate answers "yes" for a module that exists in no catalog, in any
deployment, ever.

### 1.3 Why this is not a live outage

Nothing is broken for a user today, and that is precisely the danger. The live
gate returns `true` for everything, so the frontend module gate never denies
anything. The defect is latent in the same way a disabled fire alarm is latent:
the system reports "all clear" because the check does not run.

It also means the **readiness safety net is not in force in production**. The
constitution's rule — a module renders only when it is genuinely
production-verified — has no live effect.

### 1.4 Committed chain (the other half)

`20260101000005_two_flag_module_gate.sql` gets the *semantics* right:

```sql
SELECT m.min_plan_tier INTO v_min_tier FROM module_plan_tiers m
 WHERE m.module_key = p_module_key;
IF v_min_tier IS NULL THEN
  RETURN QUERY SELECT false, false, false, NULL, NULL;  -- fail closed
  RETURN;
END IF;
```

…but it has no tenant guard, is not `SECURITY DEFINER`, and does not re-assert
its ACL. Applying it as-is would replace one defect with another.

### 1.5 The migration-chain blocker

`RETURNS jsonb` → `RETURNS TABLE(...)` is a return-type change, which
`CREATE OR REPLACE FUNCTION` cannot perform. A plain replay of the chain raises:

```
ERROR: cannot change return type of existing function
```

An explicit `DROP FUNCTION` is mandatory. That drop also silently discards the
function's ACL, resetting it to the PostgreSQL default — which grants `EXECUTE`
to `PUBLIC`, i.e. to `anon`. **Proved on the rehearsal database:**

```
naive DROP+CREATE  -> anon can execute: true
candidate          -> anon can execute: false
```

The live ACL is `{postgres, authenticated, service_role}` — deliberately no
`anon`. A naive repair would therefore have *widened* the unauthenticated
surface while fixing the logic. This is the single most important reason the
repair is not a one-line edit.

---

## 2. Decision

Merge the two halves rather than choosing one:

| property | source | rationale |
|---|---|---|
| fail-closed for unknown modules | committed chain | Commercial Constitution rule 5 |
| readiness gate reads `module_status` | committed chain | the readiness net must actually be in force |
| tier logic from `module_plan_tiers` | committed chain | single source of truth, no hardcoded key array |
| tenant guard (`assert_business_access`) | live version | `SECURITY DEFINER` bypasses RLS; this is the only boundary |
| `SECURITY DEFINER` + pinned `search_path` | live version | matches the live execution envelope |
| explicit ACL re-assertion after DROP | new | the drop widens privileges; must be closed |
| self-asserting migration | new | the migration must fail, not the customer |

### 2.1 The user-visible consequence, stated plainly

**This repair removes access, by design.** Once applied, any module without a
`module_status` row with `ready = true` becomes inaccessible. Measured live:
`module_status` holds **exactly one row** (`discovery`), and `module_plan_tiers`
holds **one row**.

So applying this candidate **without first seeding readiness would hide almost
every module from every customer.** That is the correct behaviour per the
constitution — "not-ready modules remain inaccessible" — but it is a product
decision, not a technical one, and it must be taken deliberately by the CEO
before the apply. It is the reason this file is a candidate and not a fix.

### 2.2 The three resolution options

| option | behaviour | when it is right |
|---|---|---|
| **A. Apply as-is** | modules without a readiness row disappear | only if the product intent is "ship nothing not verified", and the readiness seed is populated first |
| **B. Apply + seed readiness** | seed `module_status` for the modules genuinely production-wired, then apply | the constitutionally correct end state; needs the seed reviewed |
| **C. Defer** | leave the live fail-open in place | never recommended — it leaves rule 5 unenforced |

Recommendation: **B**, with the readiness seed authored by Developer 2 and
reviewed by the CEO as a product decision. Option A without the seed is
indistinguishable from an outage.

### 2.3 Client compatibility (verified, not assumed)

The frontend already tolerates the TABLE shape:

- `src/lib/useModuleAccess.ts` reads **object fields** (`row?.can_access === true`).
  PostgREST renders a single-row `TABLE(...)` as a JSON object, so no client
  change is required for `can_access_module`.
- The real client-side gap is `list_accessible_modules`: the committed chain
  declares `(module_key, ready, entitled)` but the client filters on
  `r.can_access === true`, which would be `undefined` for every row and would
  filter **every** module out. The candidate adds `can_access` back, matching the
  live signature the client was written against.

Grep confirms exactly two call sites, both in `useModuleAccess.ts`; there are no
`mobile/` or `supabase/functions/` consumers.

---

## 3. Rehearsal evidence

Candidate: `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_module_access_contract_repair.sql`
(26 `z`s — must sort after `998_create_all_missing_tables`, which GRANTs EXECUTE
on all functions; anything earlier cannot hold a `REVOKE`).

Suite: `tests/database/45_module_access_contract_rehearsal.sql`, registered in
`scripts/verify-local-ci.sh` and `.github/workflows/ci.yml`.

Isolated `postgres:15`, dependency chain
`ci_shim → 001 → 002 → 024 → 028 → multi_entity_foundation → two_flag_module_gate
→ tenant_rpc_authorization_closure → zz_rpc_role_authorization_closure → candidate`.

| scenario | result |
|---|---|
| clean install (candidate on a fresh chain) | **PASS** |
| upgrade path (candidate over the live `jsonb` body) | **PASS** |
| full chain (467 migrations, the CI harness database) | **PASS** |
| idempotent (applied twice) | **PASS** |
| suite exit code, candidate present | **0** |
| suite exit code, live buggy body reinstalled | **3** (correctly detects) |
| transaction-wrapped; residue created | **none** (count unchanged) |

Two fixture facts were only reachable on the full chain, and are recorded
because they change how the tier assertion must be read:

- `business_entitlements` is declared **twice** inside
  `998_create_all_missing_tables.sql`, the second variant carrying
  `feature TEXT NOT NULL`. `028_business_entitlements.sql` declares it without
  that column. A fixture setting only `features` violates NOT NULL in the full
  chain while passing against 028 alone. The fixture now detects the column and
  satisfies whichever shape is present.
- The plan CHECK permits exactly `free, starter, team, business, pro, scale`.
  **`professional` is not a valid plan value.** `resolve_plan_tier` maps
  free=0, starter=1, team=2, business=3, pro=4, scale=5 — so the fixture uses
  `team` for tier 2. (A note carried in the session ledger said
  `professional=2`; that was wrong, and the full chain is what caught it.)

15 assertions, all PASS:

```
PASS [1]  return contract is TABLE(can_access boolean, entitled boolean, ready boolean, min_tier integer, current_tier integer)
PASS [1]  columns in order: can_access,entitled,ready,min_tier,current_tier
PASS [3]  anon CANNOT execute can_access_module
PASS [4]  SECURITY DEFINER retained
PASS [4]  search_path pinned: search_path=public, extensions, auth, storage, pg_temp
PASS [6a] crm (ready+entitled) -> can_access=true (min_tier=1 current_tier=2)
PASS [6b] finance (not ready) -> can_access=false, entitled=true, ready=false
PASS [6c] unknown module -> can_access=false (FAIL CLOSED, rule 5)
PASS [6d] empty module key -> can_access=false
PASS [6e] sso (tier 3 > current 2) -> can_access=false, entitled=false
PASS [2]  cross-tenant denied (42501): NOT_AUTHORIZED
PASS [3b] list_accessible_modules returns catalog rows: 3
PASS [3b] exactly 1 accessible (crm only; finance not ready, sso not entitled)
PASS [6f] non-member denied: NOT_AUTHORIZED
PASS [7]  anon denied at the ACL: permission denied for function can_access_module
ALL CANDIDATE REHEARSAL ASSERTIONS PASSED
```

The **negative control is the reason the suite is trustworthy**: reinstalling
the exact live `jsonb` body makes it fail with exit code 3 at
`FAIL [1] return contract is jsonb (expected TABLE)`. A suite that passes against
the defect proves nothing.

### 3.1 Adjacent divergence found while rehearsing

`assert_business_access` also differs between live and committed:

| | live | committed (`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`) |
|---|---|---|
| security | `SECURITY DEFINER` | `SECURITY INVOKER` |
| body | reads `staff` directly, requires `s.is_active = true` | delegates to `is_business_member(p_business_id)` |
| message | `'Not authorized'` | `'NOT_AUTHORIZED'` |
| null guard | `auth.uid() IS NULL` → `'Authentication required'` | `p_business_id IS NULL` → `'NOT_AUTHORIZED'` |

Confirmed live: `is_business_member` **does not exist** in production, so the
committed definition would fail to resolve there. Both `staff.is_active` and
`staff.active` exist live, so the live version's column reference is valid.

The candidate calls `assert_business_access` and therefore inherits whichever
definition is in force. It does **not** depend on which one wins — the tenant
denial is verified in the rehearsal — but the divergence is a second,
unresolved instance of the same class and is recorded here for Developer 2.

---

## 4. Reproducing the evidence

```bash
# Live read-only probe (no writes; RLS is the boundary)
python3 - <<'PY'
import os, psycopg2
url = os.environ['SUPABASE_DB_URL']
if 'sslmode=' not in url: url += ('&' if '?' in url else '?') + 'sslmode=require'
c = psycopg2.connect(url); c.set_session(readonly=True)
cur = c.cursor()
cur.execute("""select pg_get_functiondef(p.oid) from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='can_access_module'""")
print(cur.fetchone()[0])
c.rollback()
PY
```

`psycopg2` is required for `sslmode=require`; `pg8000` fails the Supabase pooler
chain with `CERTIFICATE_VERIFY_FAILED: self-signed certificate in certificate chain`.
The pooler host is `aws-0-eu-north-1.pooler.supabase.com:5432`.

---

## 5. Rollback

Appendix A holds the live body verbatim. To revert:

1. `DROP FUNCTION public.can_access_module(uuid, text);`
2. Re-create it from Appendix A.
3. Re-assert the ACL to `{postgres, authenticated, service_role}` — the drop
   will have reset it to include `anon`.

Rollback is **not** behaviour-preserving in the security sense: it restores the
fail-open gate. It exists so the change is reversible without guesswork if the
readiness seeding goes wrong.

---

## Appendix A — live `can_access_module`, verbatim (rollback source)

```sql
CREATE OR REPLACE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business_id uuid; v_features jsonb; v_entitled boolean;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT business_id INTO v_business_id FROM public.get_current_staff() LIMIT 1;
  IF v_business_id IS NULL OR v_business_id IS DISTINCT FROM p_business_id THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT features INTO v_features FROM public.business_entitlements WHERE business_id=v_business_id;
  v_entitled:=COALESCE((v_features->>p_module_key)::boolean,true);
  RETURN jsonb_build_object('can_access',v_entitled,'entitled',v_entitled,'ready',true);
END; $function$;
```

Live ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
Live owner: `postgres`

---

## Appendix B — live `assert_business_access`, verbatim (reference)

```sql
CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode='42501';
  END IF;
  IF p_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND s.is_active = true
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING errcode='42501';
  END IF;
END;
$function$;
```

---

## Status ledger

| item | status |
|---|---|
| Live fail-open confirmed | **PASS** (read-only probe, 4 module keys incl. unknown) |
| Return-type divergence confirmed | **PASS** (live `jsonb` vs chain `TABLE`) |
| Naive-DROP privilege widening proved | **PASS** (anon `true` → `false`) |
| Candidate written | **PASS** |
| Clean-install rehearsal | **PASS** |
| Upgrade-path rehearsal | **PASS** |
| Idempotency | **PASS** |
| Negative control (detects the defect) | **PASS** (exit 3) |
| Suite registered in CI + local gate | **PASS** |
| Live apply | **BLOCKED** — needs the readiness decision (CEO) + Developer 2 |
| Readiness seed | **NOT STARTED** — Developer 2 |
| `assert_business_access` divergence | **NOT VERIFIED** — recorded, unresolved |
| Local CI gate (`--with-db`) | **PASS** — 57 PASS / 0 FAIL |
| Edge function gate (deno 2.9.8) | **PASS** — 21 tests |
| Live end-to-end verification | **NOT VERIFIED** — cannot be claimed from local results |
