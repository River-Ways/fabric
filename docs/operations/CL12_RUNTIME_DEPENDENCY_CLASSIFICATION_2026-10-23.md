# CL-12 runtime dependency classification — source-only draft

**Scope:** Avenize / Supabase project `kgsgqvatyleetyquffya`. Not Valoria.
**Release:** CL-12 P0 OPEN, CL-21 P1 OPEN; paid-ads NO-GO. No production writes authorized.

## Read-only live evidence, 2026-10-23

The five runtime references have been checked against live `pg_proc`, `pg_class` and function bodies:

| Function | Missing dependency | Expected result | Release status |
|---|---|---|---|
| `log_security_event` | `public.security_audit_log` table | unconditional INSERT fails | P0 — audit storage/writer repair tracked in #602 |
| `generate_portal_invitation` | `public.app_config` table | SELECT fails after invitation INSERT, transaction abort | P0-class; fix global URL configuration design |
| `link_meeting_to_crm` | `public.customers` table | `customer`-entity branch fails | P1; verify correct CRM entity design |
| `builder_dashboard` | `public.usage_cross_business_adoption()` | authorized platform-admin query fails | P2; internal-only telemetry RPC missing |
| `riverways_security_center` | `public.security_audit_log` table | both dynamic reads are inside `IF to_regclass('public.security_audit_log') IS NOT NULL THEN ... END IF` | **GUARDED_DEGRADED**, not a runtime exception and not audit restored |

`public.clients`, `public.contacts` and `public.settings` exist live. Neither `public.app_config` nor `public.customers` exists. The absent objects also have no entries in the current frontend-oriented production contract manifest. Do not blindly create new global `app_config` or `customers` tables from those names.

## Safe classification rules

The user-authored missing-dependency scanner is local/unpushed in a separate working tree and **has not been incorporated here**. `scripts/check_runtime_dependency_findings.py` is a **downstream classifier** accepting a normalized JSON report from that independently validated scanner, including the PostgreSQL `pg_get_functiondef` source of each caller. It is NOT a new exhaustive scanner, NOT proof that the input report is fresh, and NOT a substitute for catalog validation.

The classifier fails closed for missing or wrong-project input, unknown SQL forms, unguarded queries, missing functions, and misplaced guards. The only automatic guarded-degradation exception requires the **exact missing table's** `to_regclass(...) IS NOT NULL` test whose positive branch lexically encloses **every recognized SQL reference**. A generic `EXCEPTION` block, commented guard, guard for another table or earlier guard does not bypass the gate. The recognized subset is deliberately narrow; complex nested PL/pgSQL and dynamic format strings require manual review, not a false green.

Use:

```bash
python3 scripts/check_runtime_dependency_findings.py \
  --input /secure/verified_runtime_missing.json \
  --project-ref kgsgqvatyleetyquffya

python3 -m unittest tests/test_runtime_dependency_findings.py -v
```

The input JSON is `{"project_ref":"kgsgqvatyleetyquffya","findings":[{"caller":"public.generate_portal_invitation(...)","reference":"public.app_config","kind":"relation","exists":false,"functiondef":"CREATE OR REPLACE FUNCTION ..."}]}`. The classifier returns exit 1 if any blocking item remains and exit 0 only if all **submitted** findings are guarded degradation. An empty report is refused rather than presented as proof of completeness.

## Design decisions needed before migration

**Portal invitation:** Current `generate_portal_invitation` is SEC-URITY DEFINER with role-checked staff access, creates the invitation, then reads an absent **global** `app_config` table for `portal_base_url`. Preserve tenant and authorization constraints. Decide whether to use a centrally controlled canonical portal origin rather than business-scoped `settings`; enforce a trusted allowlisted host and no open redirect. Reproduce success, failed authorization and transactional rollback on an ACL-faithful PG17 clone.

**CRM meetings:** Current `link_meeting_to_crm` accepts `lead|deal|contact|customer` and checks the entity belongs to the meeting's business. Decide whether `customer` maps to existing `clients`, `contacts`, or a deliberate separate domain model. Preserve tenant validation and existing linkage consumers, test cross-tenant IDs and each entity type. Do not invent a duplicate table to silence `42P01`.

**Platform analytics:** `usage_cross_business_adoption()` is declared by `20260101000007_usage_telemetry.sql` and must retain its restricted service/admin-only scope. Repair the missing function without opening cross-business telemetry to browser roles.

**Audit:** PR #602 prepares missing audit storage and a restricted `login_failed` writer, but its review/applied status remains separate.

## Release and verification boundary

- This PR does not change canonical migration files, production table/role grants, SQL RPC implementations or the pinned convergence plan.
- The classifier must **not** be made a blocking whole-repo CI gate until its actual live scanner inputs, complete coverage and PG17 negative controls are established.
- `to_regclass` only shows a defensive code path; it does not mean audit history is healthy or that required logging exists.
- Reconcile #602/#604, finance P0 and this runtime-dependency repair onto one SHA-256-approved candidate; rehearse on a PostGIS/ACL-faithful populated PG17 replica; prove CL-21 restore; then seek separate production-write authorization. Paystack verification remains last.
