# INCIDENT: `can_access_module` contract divergence — diagnosis and repair rehearsal

**Date:** 2026-10-29
**Branch:** `fix/app-reliability-uiux-closure`
**Baseline HEAD:** `0d567c5` (verified, working tree clean)
**Severity:** P0 for the migration chain; **not** a live outage
**Status:** DIAGNOSED. Repair rehearsed. **NOT applied.** One owner decision outstanding.

---

## A. Baseline verification

| Item | Value |
| --- | --- |
| Branch | `fix/app-reliability-uiux-closure` |
| HEAD | `0d567c5` — matches the reported starting point |
| Working tree | clean |
| `origin/main` | `1fb8f88` (`ci: add isolated manual staging validation workflow`) |
| Divergence | 36 ahead / 1 behind — the 1 is a CI-only workflow file, no source overlap |
| Tests | 1404 passed / 155 files |
| Gates | schema-drift OK (261 tables / 26 RPCs / 5 buckets); dead-UI OK; design constitution PASS; `tsc` 0 |

The reported starting conditions are **accurate**. Note GitHub access was restored
this session (`git fetch` had been failing); the earlier "PR access blocked"
condition no longer applies.

---

## B. Database-chain diagnosis

### B.1 Actual contracts (Task 1.1 — read-only catalog)

**LIVE** (`public.can_access_module`):

| Attribute | Value |
| --- | --- |
| identity arguments | `p_business_id uuid, p_module_key text` |
| result | **`jsonb`** |
| `prorettype` | `jsonb` |
| `pronargs` / `pronargdefaults` | 2 / **0** (no defaulted params) |
| overloads sharing the name | **1** (all schemas) |
| `prosecdef` | **true** (SECURITY DEFINER) |
| owner | `postgres` |
| `proconfig` | `search_path=public, extensions, auth, storage, pg_temp` |
| `provolatile` | `s` (STABLE) |
| ACL | `postgres`, `authenticated`, `service_role` — **no PUBLIC**, `anon` denied |

Live body:
```sql
DECLARE v_business_id uuid; v_features jsonb; v_entitled boolean;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT business_id INTO v_business_id FROM public.get_current_staff() LIMIT 1;
  IF v_business_id IS NULL OR v_business_id IS DISTINCT FROM p_business_id
     THEN RAISE EXCEPTION 'Not authorized'; END IF;
  SELECT features INTO v_features FROM public.business_entitlements WHERE business_id=v_business_id;
  v_entitled := COALESCE((v_features->>p_module_key)::boolean, true);
  RETURN jsonb_build_object('can_access',v_entitled,'entitled',v_entitled,'ready',true);
END;
```

**COMMITTED** (`20260101000005_two_flag_module_gate.sql:62`):

| Attribute | Value |
| --- | --- |
| identity arguments | `p_business_id uuid, p_module_key text` — **identical** |
| result | **`TABLE(can_access boolean, entitled boolean, ready boolean, min_tier integer, current_tier integer)`** |
| SECURITY DEFINER | **no** |
| tenant guard | **none** |
| `search_path` | **not set** |
| fail behaviour | **closed** (`v_min_tier IS NULL` → all-false) |

Same identity arguments, different return type. `CREATE OR REPLACE` cannot change
a return type, and the migration contains **no `DROP FUNCTION`** before the
`CREATE`. Reproduced:

```
ERROR:  cannot change return type of existing function
HINT:  Use DROP FUNCTION can_access_module(uuid,text) first.
```

### B.2 Dependencies (Task 1.1)

- **Catalog-level dependents: NONE.** No view, policy, trigger or other function
  references it (`pg_depend` empty; no `pg_policies` expression matches; no
  `pg_proc.prosrc` matches).
- **Only frontend caller:** `src/lib/useModuleAccess.ts:46`, which **tolerates both
  shapes** — `Array.isArray(data) ? data[0] : data`. It reads `can_access`,
  `entitled`, `ready`; it never reads `min_tier`/`current_tier`.
- **`list_accessible_modules`** (the sidebar RPC) is a *separate* function with its
  own live jsonb-era body that also ignores `module_status` and hardcodes a
  25-key array.

**Consequence: dropping and recreating is technically safe for database objects.**
There are no dependent objects to cascade to. This is why no blind `DROP ... CASCADE`
is needed — and why one must not be used.

### B.3 Root cause (Task 1.2 / 1.3)

The live implementation is **not represented by any committed migration**:
- No repo file contains its distinctive `RETURN jsonb_build_object('can_access'`.
- `git log --all -S` for that string returns **nothing** — never committed on any
  branch.

The DB records 480 applied migrations; the repo holds 466 files. Applied-but-absent
names include `close_payment_entitlement_authority_semantics`,
`security_harden_authenticated_business_rpc_20260916`,
`harden_payment_webhook_and_entitlement_chain` — i.e. the **entitlement-authority
and RPC-hardening work was applied to live out-of-band and never committed.**

The live jsonb contract is the product of that work: it adds a real tenant guard,
SECURITY DEFINER, a pinned `search_path`, and a tightened ACL — **and it replaces
the two-flag model with a features-JSON-only model.**

**I cannot report a precise count of out-of-band migrations.** My first comparison
produced 308, but that figure is an artifact: early-era DB entries use `fabric_*` /
`m001_*` names while the repo uses `001_*` numbering, so name matching is unreliable.
A 60-name sample found 59 genuinely absent repo-wide. **The true count needs a
dedicated reconciliation pass and is not claimed here.**

### B.4 The intended contract (Task 1.3)

**The canonical documentation is explicit, and it is authoritative.** These are not
my inferences:

`docs/commercial/AVENIZE_COMMERCIAL_CONSTITUTION.md`:
> PLAN ENTITLEMENT ∩ MODULE READINESS ∩ USER AUTHORIZATION
> 1. Plan determines business entitlement. 2. **Module readiness determines whether
> Avenize has actually wired the capability.** 3. User role/RLS determines individual
> access. 5. **Unknown modules fail closed.**
> The authoritative module access answer is `can_access_module(business_id, module_key)`.

`docs/data/AVENIZE_ENTITLEMENTS.md` (v2.0):
> A module renders only when both conditions are true: **entitled** …
> **ready** — `module_status.ready` is true and the module has been production-verified.
> **Unknown modules fail closed.**

**The live implementation violates documented rule 5 and drops the readiness flag
entirely.**

> **PROVENANCE CORRECTION (2026-10-29, later).** The table below is from a
> *local* reproduction on a production-shaped postgres:15 — it is NOT live
> evidence. The live defect has since been confirmed directly, by read-only
> probe, and the live result matches this table exactly. Live evidence, the
> measured blast radius (`features = '{}'` on all 39 entitlement rows), the
> privilege-widening proof, the repaired candidate and its rehearsal are in
> `docs/operations/MODULE_ACCESS_DECISION_2026-10-29.md`. Read that file for
> the current state; this incident doc records the detection.

| Scenario | LIVE | COMMITTED |
| --- | --- | --- |
| Unknown module (in no catalog) | `{can_access: true, entitled: true, ready: true}` | `{can_access: false, entitled: false, ready: false}` |
| `crm` in tiers, `module_status` row absent | `{can_access: true, …}` | `{can_access: null, …}` |

The live gate returns **`can_access: true` for a module that does not exist in any
catalog**. It also reports `ready: true` unconditionally, so a capability that is
not production-wired still renders.

**Answering the directive's questions directly:**
- *Which shape do app callers expect?* Neither exclusively — the sole caller tolerates both.
- *Which shape do DB callers expect?* None exist.
- *Do they enforce permissions differently?* **Yes, materially** — see the table above.
- *Ambiguous overloads / defaults?* **No.** One overload, zero defaults, so no ambiguity risk.
- *Does changing the return type require changing dependents?* **No** DB dependents; the one
  frontend caller already handles both.
- *Which migration introduced the divergence?* An out-of-band, uncommitted migration
  (the entitlement-authority work). Not identifiable to a file.
- *Can the intended contract be restored without weakening authorization?* **Yes, but
  only with an explicit re-grant** — see B.6.

**Recommendation: the COMMITTED (two-flag, fail-closed) contract is the intended one**,
because the canonical constitution names it, and because the live behaviour
contradicts a documented security rule. The live version's tenant guard, SECURITY
DEFINER and `search_path` are **improvements that must be carried into the repair** —
this is a merge of the two, not a choice of one.

### B.5 The `module_status` question (Task 1.5)

Both prior claims **verified true**:
- live `module_status` = **1 row** (`discovery`); `module_plan_tiers` = **1 row**.
- The live gate **never reads `module_status`** — nor does `list_accessible_modules`.

Classification: **a separate hardening requirement, not a release blocker, and not
P0.** The app is not broken today because the live gate ignores the table. The
real issue is that the **two-flag safety net documented in the constitution is not
in force live**, so `ready` is effectively `true` for everything. That is a genuine
gap but it does not deny access or leak data. **It is not a P0 merely because a
table has one row** — and no rows were added to make the count look right.

### B.6 Repair rehearsal (Task 1.4) — and a SECURITY REGRESSION it exposes

Rehearsed on a disposable `postgres:15`, both paths.

**Clean install** (no pre-existing function): the committed `CREATE` succeeds; no
`DROP` needed. **PASS.**

**Upgrade** (production-shaped live jsonb present):
1. committed `CREATE` without `DROP` → hard error. **Reproduced.**
2. `DROP FUNCTION IF EXISTS public.can_access_module(uuid, text)` then `CREATE` → succeeds.
3. **But `DROP` discards the ACL, and the new function falls back to PostgreSQL's
   default `PUBLIC EXECUTE`.**

Measured after a naive `DROP`+`CREATE`:

| grantee | live (before) | after naive DROP+CREATE |
| --- | --- | --- |
| `authenticated` | EXECUTE | EXECUTE |
| `service_role` | EXECUTE | EXECUTE |
| **`anon`** | **denied** | **EXECUTE — via PUBLIC** |

`has_function_privilege('anon', …)` went **`false` → `true`**.

**This is the trap in the obvious repair.** The function now carries a tenant guard,
so `anon` still cannot read another tenant's data — but it re-opens an
unauthenticated execution surface that the live state had deliberately closed, and it
contradicts the project's own standing rule that closure must be re-asserted in a
`zz_`-sorted file because the 998 blanket grant sorts last. **A repair that only
adds `DROP` + `CREATE` would silently widen privileges.**

**The repair must therefore:** `DROP` by exact identity arguments → `CREATE` with the
canonical TABLE return **plus** the live version's SECURITY DEFINER, pinned
`search_path`, and tenant guard → then **explicitly** `REVOKE ALL … FROM PUBLIC, anon`
and `GRANT EXECUTE … TO authenticated, service_role`, re-asserted in a file that
sorts after the 998 blanket grant.

**Not written. Not applied.** Sequencing depends on the open decision below.

### B.7 OUTSTANDING OWNER DECISION

The repair cannot be finalized until one question is answered, and it is **not mine
to answer**:

> **Should `module_status` / `module_plan_tiers` be re-seeded to the 22/25 documented
> modules as part of this repair?**

- If **yes**, the two-flag contract is restored *and* the readiness gate becomes
  meaningful — but every module must then be genuinely production-verified, or the
  gate will (correctly) hide modules that currently render.
- If **no**, restoring the fail-closed contract alone will **hide modules** that the
  live gate currently shows, because `module_status` has one row. That is a
  deliberate behaviour change, not a bug fix, and it needs product sign-off.

Either way the return-type divergence must be resolved first, since it blocks the
entire chain. **Per the directive: if the correct contract remains uncertain, stop at
a diagnostic report.** The return-type repair is clear; the seeding decision is not.

---

## C. Zagace research (Workstream 2)

### C.1 Every route attempted

| Route | Result |
| --- | --- |
| Tavily search + extract | **HTTP 432** — plan usage limit (retried this session, still 432) |
| `https://zagace.com` | resolves to **192.168.9.43 — a private IP** |
| `https://www.zagace.com` | Cloudflare **Error 1002 "DNS points to local or disallowed IP"** |
| `app.` / `api.` / `docs.` / `help.zagace.com` | **NXDOMAIN** |
| `zagace.co` / `zagace.io` | NXDOMAIN |
| Wayback Machine (`archive.org/wayback/available`) | `{"archived_snapshots": {}}` — **no snapshot** |
| GitHub repo search `zagace` | 10 results, **all unrelated** (Spanish student coursework) |
| Apple iTunes Search API | 8 results, **all unrelated** |
| DuckDuckGo HTML | bot CAPTCHA |
| Bing | returned **entirely irrelevant** results (Jimmy John's) |
| Crunchbase product page | HTTP 403 |

**Zagace's own public web presence is offline** — its apex DNS record points at a
private address, which is an owner-side misconfiguration, not a network problem here.
That is a verifiable fact about the domain, and it is the honest explanation for why
no capability could be sourced.

### C.2 Status

Per the directive's evidence taxonomy: **every Zagace capability is INACCESSIBLE**,
not UNVERIFIED — evidence could not be obtained because the sources do not resolve.
**No Zagace claim is made.** Filling the comparison from recollection would be
fabrication, which the directive explicitly forbids and which would be the single
most damaging thing this report could do: a competitor feature list invented by an
AI is indistinguishable from a researched one once it is written down.

**Recovery recommendation:** the comparison is unblockable from this environment.
It needs either (a) Tavily quota restored or a replacement research API, or (b) a
working Zagace property (site, app listing, or documentation) to inspect. Until then
the column stays empty.

### C.3 Remaster suitability (Task 2.2)

`github.com/thenavidm/remaster` — inspected via the GitHub API.

| Attribute | Value |
| --- | --- |
| License | **Apache-2.0** (permissive; compatible) |
| Version | 0.2.1 |
| Language | JavaScript, `node >=18` |
| Created / pushed | 2026-10-04 / **2026-10-04** — pushed once, never updated |
| Stars / forks | 9 / 3 |
| Open issues | 0 |
| Content | Agent-skill Markdown (`skills/clone/SKILL.md` + 7 references), 2 Claude agent files, plugin manifests. **~106 entries, no runtime service.** |
| Declared reach | the pages you point it at, Apple iTunes lookup, Hacker News API, IANA RDAP, Cloudflare DoH — **no telemetry, no accounts, never handles credentials** |
| Writes | `remaster/` folder, one `DESIGN.md`, one `.gitignore` line |

**Assessment: suitable for a contained research pilot; NOT for production use.**

It is a documentation-and-script skill with no hosted component and no dependency to
install into the app, which matches the directive's constraint. It self-describes as
a *cloner* for "reverse engineering, competitor research, design tokens, DESIGN.md,
clean-room rebuild" — so it is aimed at exactly the reconnaissance the directive
wants, **but its core purpose (cloning an app's expression) is the part Avenize must
not use.** Only its reconnaissance/clean-room discipline is appropriate: describe
behaviour, workflows, data concepts and acceptance criteria — never reproduce
proprietary expression, branding or assets.

**Caveats:** 9 stars, single push, no issue history — low maturity, so treat its
output as a lead to verify, not as evidence. **It cannot help here regardless**,
because the target (Zagace) has no reachable public surface to inspect. Pilot
deferred until a reachable source exists.

---

## D. Avenize capability assessment (Workstream 3)

The directive asks for verification of the previously reported statuses. **This pass
did not re-verify them** — Workstream 1 consumed the session, and re-verifying each
to the directive's bar (authorization, integrity, end-to-end behaviour) is real work
that would otherwise be padded. They remain **provisional**, exactly as the directive
frames them.

One correction stands from the prior pass and was re-confirmed structurally: the
earlier "ABSENT" findings for `vendors`, `purchase_orders`, `purchase_order_items`
were **false negatives** from a search that did not allow the `public.` prefix; all
three exist in `045_purchase_vendor_workflow.sql`.

**No implementation was proposed and nothing was rebuilt.** Marketing segmentation
remains a **candidate**, not a commitment — and per the directive it must not divert
attention while the chain is unresolved.

---

## E. Next actions

**Highest-priority task: resolve the `can_access_module` return-type divergence.**

*Why it is safe:* rehearsed on a disposable database; **zero catalog dependents**; the
sole frontend caller already handles both return shapes; and the required ACL
re-grant is identified and measurable.

*Why it is not yet actionable:* the seeding decision in **B.7** is an owner call, and
restoring the fail-closed contract without re-seeding will hide modules — a
behaviour change requiring product sign-off, not an engineering fix.

*Exact steps once decided:*
1. Confirm the intended contract (recommended: two-flag fail-closed, per the constitution).
2. Author a migration sorting **after** the 998 blanket grant containing:
   `DROP FUNCTION IF EXISTS public.can_access_module(uuid, text);` → `CREATE` with the
   canonical TABLE return **plus** SECURITY DEFINER, pinned `search_path` and the live
   tenant guard → `REVOKE ALL … FROM PUBLIC, anon` → `GRANT EXECUTE … TO authenticated, service_role`.
3. Rehearse both paths; assert `has_function_privilege('anon', …) = false`.
4. Add a **return-type** check to the contract tooling — the manifest records
   signatures but not return types, which is the blind spot that let this pass every
   existing gate. **This is the durable fix**; without it the same class recurs.
5. Hand to Developer 2 for the live apply.

---

## F. Change and release statement

| Item | Value |
| --- | --- |
| Files changed | this report; one `AGENTS.md` entry |
| Commit | docs only |
| Tests run | 1404/1404 passed (155 files) |
| Production writes | **none** |
| Migrations applied | **none** |
| Push / merge / deploy / billing | **none** |
| Paid spend | **none** |
| DB access | **read-only** (`set_session(readonly=True)`); all rehearsal on disposable `postgres:15` |
| Secrets in chat | **none** |

**Ads-gate decision: NO-GO — unchanged.** Production freeze intact. Completing this
diagnosis does not certify the release, and the repair above is a proposal, not an
applied change.

**Honest limitation:** this report establishes the divergence, the root cause, the
dependency surface, the intended contract and a rehearsed repair. It does **not**
establish a precise count of out-of-band migrations, and it does **not** verify the
Workstream 3 capability statuses. Both are stated as open rather than estimated.
