# Correction — enforcement-path trace of the two authentication controls

Date: 2026-10-24
Supersedes the P1/P2 framing in
`CONVERGENCE_107_OBJECT_INVENTORY_2026-10-24.md` and the handover comment.
Read-only. Every probe rolled back.

## Why this correction exists

The review raised the decisive test: *"a function being revoked from
public-facing roles is not automatically a vulnerability; the question is
whether a trusted backend path can invoke it safely and whether the control
actually operates."*

I had not traced that path. I have now. **One of my findings was wrong and one
was framed too broadly.** Both are corrected below.

## CORRECTION — P2 was wrong as stated

I reported: *"brute-force protection is not enforcing on live."* **That is
incorrect.**

What I had established was only that `check_auth_rate_limit`,
`record_auth_failure` and `reset_auth_rate_limit` are revoked from `anon` and
`authenticated`. I inferred from that — plus the absence of an `src/` caller —
that no limiting was operating. That inference skipped the server-side path.

Tracing it:

| Path | Exists | Caller | Works |
|---|---|---|---|
| `consume_auth_rate_limit` | **yes** | `_shared/passkey-rate-limit.ts` via the `webauthn` edge function, `service_role` | **yes** |
| `check_auth_rate_limit` / `record_auth_failure` / `reset_auth_rate_limit` | yes | **none** — not in `src/` (tests only), not in any edge function, DB function, trigger or cron job | n/a |

`consume_auth_rate_limit` is exercised as `service_role`, and it **throttles
correctly**:

```
c1: (t,1,0)   allowed
c2: (t,2,0)   allowed
c3: (f,3,300) blocked, 300s lockout
c4: (f,3,300) blocked
c5: (f,3,300) blocked
```

It also **fails closed** — bad input or an RPC error returns `503`, not `allowed`.
That is the correct posture, and it is the opposite of the fail-open behaviour I
attributed to the system.

**So the accurate statement is:** the passkey rate-limit path exists and works,
and is properly server-side. The revoked grants are correct least-privilege, not
a defect. The three client helpers are **unused capability** — dead code with
tests, never wired into a login flow. Password-based login therefore has no
DB-backed limiter, but it also has no wired caller asking for one; Supabase's
built-in throttle is the operating control there.

**My error in one line:** I read "revoked from public roles" as "control
inoperative" without tracing whether a trusted path invoked it — exactly the
mistake the review warned against. A revoked grant is not a finding; it is the
expected posture until a caller is shown to be broken by it.

### Sub-correction — a test artifact I nearly reported as behaviour

My first version of the throttle trace issued each call in a **separate
transaction**. Each one rolled back and reset the counter, so it printed
`(t,1,0)` five times and would have "confirmed" no throttling. All calls must run
in one transaction. This is recorded because it is the same class of error as the
substring scan earlier: a measurement artifact read as a finding.

## CORRECTION — P1 is real, but it is a broken control, not an exposure

The two-layer failure is confirmed and unchanged:

| Caller | Result |
|---|---|
| `anon` | `ERROR: permission denied for function log_security_event` |
| `authenticated` | `ERROR: relation "public.security_audit_log" does not exist` |

But the correct characterisation matters:

- `anon` is **denied**. The control fails **closed** — no unauthorized caller can
  write an audit record. There is no exposure here.
- The `authenticated` path fails on a missing relation.
- Its only caller is the browser (`Login.tsx:133`, pre-auth, failed-login
  branch). No edge function, DB function, trigger or cron job calls it.

**So the accurate statement is:** authentication security-event capture is
**inoperative** — not exploitable. The defect is that a security control does not
work, and fails silently (fire-and-forget collapsed into one bounded console
warning, so nothing reaches the user or monitoring). Severity is
"control inoperative / audit blind spot", which is a genuine release blocker for
a paid-ads gate but is **not** a data-exposure or privilege-escalation finding.

I should not have described it as a "security-control failure" without
separating "does not work" from "can be abused". They are different, and only the
first is demonstrated.

## Revised status of the two controls

| Control | Verdict | Evidence |
|---|---|---|
| Passkey rate limiting | **Operates correctly** | `consume_auth_rate_limit` throttles `t,t,f,f,f`, fails closed, server-side only |
| Password login limiting | **Not wired** | client helpers unused; Supabase built-in throttle is the control |
| Auth security-event capture | **Inoperative, fails closed** | `anon` denied; `authenticated` hits a missing relation; no server-side caller |

## What this changes for the primary developer

- **Do not** grant EXECUTE on the client helpers to `anon` to "fix" P2. There is
  no caller and no defect. Doing so would widen the surface for no benefit —
  the change I would have implied is the wrong one.
- **Do not** treat the revoked grants as a vulnerability. They are correct.
- P1 still needs work, but the decision is narrower than I framed it: choose the
  canonical audit store (the supported lineage may not be `security_audit_log` at
  all), then make the pre-auth path able to write to it without exposing a
  privileged logging function. The reviewer's caution against creating
  `security_audit_log` blindly is well placed — several audit sinks already
  exist live (`audit_logs`, `avenize_audit_events`, `governance_audit_log`,
  `sso_audit_log`, `webauthn_audit_log`, `platform_admin_audit_logs`,
  `decision_audit_log`).
- The PG17 rehearsal and the channel-policy tests are unaffected by this
  correction and remain required.

## Standing, unchanged

Production frozen; no writes performed; no migration, code, workflow or
privilege change made. Paid ads **NO-GO**. PR #619 remains a draft and is not
merge-certified. The CI runner outage remains a separate infrastructure blocker
(`runner-probe` `40120244849`: `runner_id=0`, `steps=0`, 4.0s).
