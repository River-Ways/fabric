# Inventory of the 107 objects outside the approved migration set

Date: 2026-10-24
Candidate: `reconcile/pre-ads-final-fail-closed` @ `7f74860a`
Method: read-only catalog inspection of live (`SUPABASE_DB_URL`). No writes.
Scope: every contract object absent from live and **not** in
`convergence_plan.approved.json`.

## Headline

| Disposition | Count |
|---|---|
| Referenced by a live database object | **2** |
| No live reference of any kind | **105** |
| **Total** | **107** |

Of the two, **one is a live production defect today** and the other is latent
behind an authorization gate.

## Method — and why the first pass was wrong

The first pass matched object names as substrings across function bodies,
triggers, policies, cron commands, defaults, indexes and FK constraints. It
reported `rate_limits` as referenced 11 times. That was false: `rate_limits`
is a substring of `auth_rate_limits`, which is the table live actually has.
`increment` likewise matched `increment_email_clicks`.

Matching is now on identifier boundaries with self-references excluded, so an
object is not counted as its own dependency. The count fell from 11 to 2. **A
substring scan would have manufactured 9 dependencies that do not exist** and
sent the primary developer chasing them.

## Finding 1 — `log_security_event` is inoperative on live (P1)

**Characterisation matters here: this is a control that does not work, not an
exposure.** The `anon` path is *denied* — the control fails **closed**. No
unauthorized caller can write an audit record.

`public.log_security_event` fails for **every** caller, in two distinct layers.
Both verified by invocation inside rolled-back transactions using the real
signature (`p_event_type text, p_user_id uuid DEFAULT NULL, … p_success boolean DEFAULT true`):

| Caller | Result |
|---|---|
| `anon` | `ERROR: permission denied for function log_security_event` — fails **closed** |
| `authenticated` | `ERROR: relation "public.security_audit_log" does not exist` |

Layer 1 is a grant gap: `anon` has **no** EXECUTE, which is correct
least-privilege and is **not** a vulnerability. Layer 2 is a missing object: the
function body's INSERT targets `public.security_audit_log`, which does not exist
in **any** schema on live (checked; only `audit_logs`, `webauthn_audit_log`,
`platform_admin_audit_logs`, `governance_audit_log`, `sso_audit_log`,
`decision_audit_log` exist). The INSERT is unconditional — no fallback branch, no
`to_regclass` guard.

```sql
-- executed verbatim by the live function, line 12
INSERT INTO public.security_audit_log(event_type, user_id, email, ip_address,
                                      user_agent, business_id, metadata, success)
```

The only other reference, in `riverways_security_center`, **is** correctly
guarded with `to_regclass(...) is not null`. `log_security_event` is not.

**Impact.** `src/lib/authSecurity.ts` → `logSecurityEvent()` is called from
`Login.tsx` line 133 as `logSecurityEvent('login_failed', identifier, false, …)`.
That call happens **before** authentication, so it runs as `anon` and hits
Layer 1. Either layer fails the call. **Authentication security-event capture is
therefore not working in production at all.**

The failure is invisible by design: the caller is fire-and-forget and collapses
both layers into one bounded console warning
(`"[authSecurity] log_security_event unavailable; check RPC grants and
migrations"`). Nothing surfaces to the user and nothing reaches monitoring, which
is why this has gone unnoticed.

**Why the approved set does not fix it.** `security_audit_log` is defined by
`999_security_fixes.sql` and `zzz_auth_protocol_repair.sql`; **neither is in the
approved set**. Applying the approved 29 migrations leaves both layers broken.

**Disposition required.** Two independent fixes: grant EXECUTE to `anon` (the
call site is pre-auth by design), and either bring the defining migration into
the approved set or repoint the INSERT at an existing audit sink. This is a
security-control gap, not merely a missing object, and should be resolved before
the ads gate independently of the wider convergence question.

## Finding 1b — brute-force protection: CORRECTED, not a defect

> **This finding was wrong as first written and is corrected here.** See
> `SECURITY_CONTROL_TRACE_CORRECTION_2026-10-24.md` for the full trace.

I originally reported that login brute-force limiting "is not enforcing". That
inference was invalid: I reasoned from revoked grants plus the absence of an
`src/` caller, without tracing the server-side path — the exact mistake the
review warned against.

| Path | Exists | Caller | Works |
|---|---|---|---|
| `consume_auth_rate_limit` | yes | `_shared/passkey-rate-limit.ts` via the `webauthn` edge function, `service_role` | **yes** |
| `check_auth_rate_limit` / `record_auth_failure` / `reset_auth_rate_limit` | yes | none — not in `src/` (tests only), no edge function, DB function, trigger or cron job | n/a |

`consume_auth_rate_limit` throttles correctly (`t,t,f,f,f`, lockout at the limit)
and **fails closed** (503) on error or bad input. The revoked grants are correct
least-privilege, not a vulnerability. The three client helpers are **unused
capability** — dead code with tests, never wired into a login flow.

**Do not grant EXECUTE on the client helpers to `anon`.** There is no caller and
no defect; that change would widen the surface for no benefit.


## Finding 2 — `builder_dashboard` calls an absent function (P3, latent)


`public.builder_dashboard` calls `public.usage_cross_business_adoption`, which
is absent from live. The call sits **after** the `is_platform_admin()` gate, so
a non-admin caller returns early and never reaches it. It breaks only for a
platform admin — i.e. the Riverways operator, not a customer.

**Disposition.** Lower priority than Finding 1, but it means the builder
dashboard is non-functional for its only intended user. Same fix shape: either
the defining migration joins the approved set, or the call is made resilient.

## The other 105 objects — no dependency evidence found

No function body, trigger, policy, cron command, column default, index or
foreign key in live references any of them. Per the requirement not to ignore
them merely because application source does not reference them, each was checked
against the live catalog rather than against `src/`. The result is that the live
database itself does not depend on them.

This does **not** mean they are unnecessary — it means nothing currently running
in production would break if they stayed absent. Categories observed:

- **Cron-driven detectors** (`detect_contracts_expiring`, `detect_payroll_due`,
  `scan_all_business_exceptions`, `run_platform_health_check`). Live has 13
  `cron.job` entries; none references these. If a scheduled capability is
  expected, its absence is a missing feature rather than a regression.
- **Trigger helpers** (`generate_po_number`, `generate_property_slug`,
  `sync_organogram`, `update_property_status`). Live triggers do not reference
  them, so the equivalent behaviour is either inlined elsewhere or not wired.
- **RLS/authorization helpers** (`can_access_channel`, `can_act_on_approval`,
  `can_manage_handoff`, `has_business_role`, `is_business_member`). Live uses a
  parallel naming lineage (`is_channel_member`, `enforce_approval`) — see the
  channel-policy risk below.
- **Intelligence RPCs** (`intelligence_cashflow_forecast`,
  `intelligence_early_warnings`, `intelligence_sales_performance`).
- **Cost-governor** set (`cost_governor_*`) from `20260824170000`.

Each needs a disposition from the primary developer: bring in, supersede
explicitly, or mark obsolete. My evidence constrains the *risk* (nothing live
breaks) but not the *intent*, which is a product decision.

## Environmental finding — the rehearsal uses the wrong major version

| Environment | PostgreSQL |
|---|---|
| **Live production** | **17.6** |
| Local rehearsal containers | 15 |
| CI migration job | 15 |

Every rehearsal so far has run on PG15 against a PG17 production database. That
is not equivalent for a migration-compatibility question. Live also carries
`pg_cron`, `pg_net`, `pgvector`-adjacent `pg_stat_statements`, `postgis`,
`pgcrypto`, `supabase_vault`, `uuid-ossp` — and `cron.job` has 13 live entries
that a rehearsal must account for.

**Recommendation:** rehearse on `postgres:17`. I have pulled the image. A
migration that applies on 15 and fails on 17 (or vice versa) would otherwise
only be discovered in production.

## Risk carried forward — channel-policy replacement: WITHDRAWN

> **Corrected.** I originally wrote that
> `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` is in the
> approved set and would replace live's working policies. **It is not in the
> approved set** — verified: `channel-related files in approved set: NONE`. The
> approved apply therefore does not touch the channel policies, and the
> regression risk I raised does not apply. See
> `CHANNEL_POLICY_RISK_WITHDRAWN_2026-10-24.md`.

Live enforces `channels` / `channel_members` / `messages` with
`is_channel_member` (`prosecdef=true`, verified no recursion), and zero live
policies reference `can_access_channel`. The private-channel leak the closure's
header describes is **not** present in the current live policy set.

What the isolated PG17 rehearsal did find: that closure is **not
self-contained**. It is `LANGUAGE sql`, so its body resolves at `CREATE` time,
and it calls `is_business_member` — which exists on live as **0 functions** and
is defined only in `zz_rpc_role_authorization_closure.sql`, itself outside the
approved set. Applied against live's catalog it fails:

```
ERROR:  function public.is_channel_member(uuid) does not exist
```

That blocks the closure specifically, not the approved apply. It belongs in the
105-object disposition.


## Exit-criteria status

| Criterion | State |
|---|---|
| All 107 have a disposition | Evidence complete; **intent decisions outstanding** |
| Referenced-by-a-live-object subset resolved | **Not met** — 1 live P1 defect, 1 latent |
| Rehearsed on a production-equivalent baseline | **Not met** — PG15 vs live PG17 |
| Channel policies pass positive/negative/no-recursion | **Not met** — not yet rehearsed |
| 14 customer-facing objects verified | **Not met** — covered by the plan, not yet proven |
| CI executed | **Not met** — no runner allocated |
| Production writes | None performed |

Paid ads: **NO-GO.**

Not merge-certified. Verification only — no code, migration, workflow or
production configuration was changed.
