# Release gate — 2026-12-18 (Automation E monitor run)

**Status: `NO-GO`**

**Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main` HEAD, tree
`5e585da392eea10620c3b3d3c2d262a9e3d6702d`, committed 2026-11-26 16:55:49 -05:00).

This report is a recalculation from fresh evidence. It is not a certification, and
no certification is declared here.

## Infrastructure truth first

Runners **are** being allocated for PR-triggered CI (run `50250587047` on
`f69314ed`, 16/16 jobs, `runner_id` 1000053321–1000053366, all success). The
blanket "no runner can ever be allocated" premise no longer holds globally — but
on **this candidate** the release CI never executed:

All **12** push-triggered workflows on the candidate (2026-11-26T21:55Z) were
infrastructure-blocked, including `ci.yml` run
[45901439889](https://github.com/akinsify00511-cpu/fabric/actions/runs/45901439889)
(14 of 16 jobs `runner_id=0` with 0 steps; the other two skipped). Runners were
allocated again only for later scheduled runs on the same SHA.

| Workflow | Run | Executed? | Conclusion |
| --- | --- | --- | --- |
| `ci.yml` (push) | [45901439889](https://github.com/akinsify00511-cpu/fabric/actions/runs/45901439889) | **No** — 14/16 jobs `runner_id=0`, 0 steps | `failure` (infrastructure) |
| `ci.yml` (dispatch) | [46201544801](https://github.com/akinsify00511-cpu/fabric/actions/runs/46201544801) | **No** — all 16 jobs `runner_id=0`, 0 steps | `failure` (infrastructure) |
| Avenize Control Plane | [50026093902](https://github.com/akinsify00511-cpu/fabric/actions/runs/50026093902) | Yes, `runner_id=1000051881`, 15 steps | `failure` — genuine |
| Free Security Certification | [49369298337](https://github.com/akinsify00511-cpu/fabric/actions/runs/49369298337) | Yes, `runner_id=1000050631…636` | `failure` — genuine |
| Contract Sentinel | [50233943099](https://github.com/akinsify00511-cpu/fabric/actions/runs/50233943099) | Yes, `runner_id=1000053207` | `failure` — missing production credentials |
| Platform Ops Cron | [50037150100](https://github.com/akinsify00511-cpu/fabric/actions/runs/50037150100) | Yes, `runner_id=1000051882` | `failure` — missing secrets |
| Standalone Feature Gate | [50234893565](https://github.com/akinsify00511-cpu/fabric/actions/runs/50234893565) | Yes, `runner_id=1000053209`, 7 steps | **success** |

Last successfully executed CI on the candidate: run `50234893565`
(Standalone Feature Completeness Gate). It is not the release CI gate, so it
cannot stand in for `ci.yml`.

## Local recomputation (this sandbox)

| Command | Exit | Result |
| --- | --- | --- |
| `node scripts/ads-readiness-gate.mjs` | 1 | 12 PASS / **1 FAIL** / 2 BLOCKED / 5 NOTE |
| `python3 scripts/validate_convergence_plan.py` | 0 | PASS |
| `node scripts/agent-harness-gate.mjs` | 0 | PASS (`unresolved: []`) |
| `npm run security:all` | 0 | PASS (604 files secret-scanned, ASAL-5 gate, 6 entrypoint audits) |
| `bash scripts/test_convergence_guards.sh` | 0 | 21 guards passed, 0 failed |
| `npm audit --audit-level=high --omit=dev` | 1 | **3 high severity** production vulnerabilities |
| `python3 scripts/security_launch_audit.py` | 2 | 1 BLOCKED + 6 WARN controls (exit 2 = unresolved, not hard fail) |

Environment: node v24.22.3, npm 12.2.2, python 3.13.15. No database in the
sandbox, so no DB-dependent suite was run.

## Spot-checks of LAUNCH_GATE claims (recomputed, not copied)

Rather than repeating the document's own status column, three P0 Money claims were
re-verified against the code at the candidate SHA:

| LAUNCH_GATE claim | Re-checked evidence | Result |
| --- | --- | --- |
| #2 `subscription-checkout` retired as HTTP 410 | `supabase/functions/subscription-checkout/index.ts:30` returns `{ status: 410 }` | SOURCE-CONFIRMED |
| #10 webhook signature verification (HMAC SHA-512, timing-safe) | `supabase/functions/paystack-webhook/index.ts:5-14` — `crypto.subtle` HMAC/SHA-512, length pre-check, XOR-accumulated mismatch loop | SOURCE-CONFIRMED |
| #5 failed payment → no entitlement; #8 idempotent webhook | same file — `charge.failed` only marks the ledger row `failed` (`neq('status','success')`), success path requires Paystack verify + amount/currency match and an atomic `eq('status','pending')` claim; dedupe on `payment_webhook_events.event_id` | SOURCE-CONFIRMED |

These confirm the code shape only. They do not substitute for the live payment
lifecycle proof that LAUNCH_GATE item #11 still requires.

## Unresolved blockers

| # | Class | Blocker | Evidence |
| --- | --- | --- | --- |
| B1 | `security` | 3 high-severity production dependency advisories | local `npm audit` exit 1; run 50026093902 `dependency-audit` FAIL; DOMPurify ≤3.4.18 in CI output |
| B2 | `security` | Secret scanning fails: Gitleaks "leaks found: 50", TruffleHog exit 183; historical purge control BLOCKED | run 49369298337 Gitleaks/TruffleHog steps; `security_launch_audit.py` control 2 |
| B3 | `code-defect` | Unit tests fail on the candidate | run 50026093902 `unit-tests` exit 1 (307.48 s) |
| B4 | `code-defect` | MobSFscan ERROR findings: tapjacking, StrandHogg 1.0/2.0, cleartext HTTP in JS | run 49369298337 step 4 |
| B5 | `code-defect` | ads gate FAIL — runner-label wiring mismatch: gate wants `runs-on: [self-hosted, avenize-free]`, workflow declares `[self-hosted, Windows, X64, avenize-free]` | `scripts/ads-readiness-gate.mjs:118`, `.github/workflows/free-self-hosted-certification.yml:20` |
| B6 | `security` | 6 WARN controls unresolved (effective RLS inventory, per-route auth matrix, two-tenant isolation, mass-assignment audit, auth throttling, bot protection, per-route input validation) | `security_launch_audit.py` controls 4, 6, 7, 8, 11, 12, 14 |
| B7 | `infrastructure-blocked` | No executed release CI on the candidate SHA: both `ci.yml` runs are runnerless (push run 45901439889, 14/16 jobs `runner_id=0`; dispatch run 46201544801, 16/16 `runner_id=0`) | `/actions/runs/45901439889/jobs`, `/actions/runs/46201544801/jobs` |
| B8 | `external-evidence-required` | Production contract/journey verification cannot run: `SUPABASE_URL`/`SUPABASE_KEY` and service-role/E2E account absent | run 50233943099 log |
| B9 | `external-evidence-required` | Health/reconcile cron blocked: `SUPABASE_URL`, `PLATFORM_HEALTH_CRON_SECRET`, `PAYSTACK_RECONCILE_CRON_SECRET` missing | run 50037150100 step 2 |
| B10 | `external-evidence-required` | Real payment lifecycle proof and production auth matrix outstanding | `LAUNCH_GATE.md:25` and closure steps 2–3 |
| B11 | `code-defect` | Issue #614 (convergence provenance) still OPEN | `gh issue view 614`, updated 2026-11-27 |

## Evidence classes

- **SOURCE-CONFIRMED:** workflow YAML, gate script logic, issue #614 state, run/job metadata.
- **TEST-CONFIRMED:** the five passing local gates plus the two failing local gates above.
- **SECURITY-CONFIRMED:** `npm audit` 3 high, Gitleaks/TruffleHog CI failures, MobSFscan ERROR findings.
- **INFERRED:** B5 is a label-string mismatch, not a missing workflow (read from both files).
- **UNRESOLVED:** live payment lifecycle, production auth matrix, production contract/journeys, effective RLS inventory, historical secret purge.
- **BROWSER-CONFIRMED:** none — no production browser probe was authorized or attempted.

## Next permitted action

Dispatch `.github/workflows/ci.yml` on the candidate SHA to replace the two
infrastructure-blocked runs with executed evidence, and fix B1 (dependency
upgrades) and B5 (runner-label alignment) in parallel. Recompute the gate from
fresh evidence on the resulting SHA; do not carry this `NO-GO` forward.

---

Machine-readable artifact: `.artifacts/release-gate.json` (`.artifacts/` is
gitignored by repository policy, so this report is the tracked copy).
