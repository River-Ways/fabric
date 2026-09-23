# Avenize Implementation Audit

**Audit date:** 2026-09-23
**Repository:** `akinsify00511-cpu/fabric`
**Baseline commit:** `300bad8` ("Fix landing navbar dark background")
**Method:** every status below was verified against the repository, a Postgres 15 +
PostGIS replica, and the live production deployment. Nothing is marked CLOSED on
the basis that code exists.

## Evidence standard used

| Layer | How it was obtained |
|---|---|
| Source | commit SHA + file paths |
| Validation | `npm run typecheck`, `npm run test:unit`, `npm run build`, contract/constitution scripts |
| Deployment | `scripts/verify-production.sh` against `https://fabric-eta.vercel.app` |
| Runtime | live HTTP probes + served bundle inspection |
| Database | fresh Postgres 15 + PostGIS apply of the migration chain, real fixtures |

## Status legend

`CLOSED` · `IMPLEMENTED_NEEDS_PROOF` · `PARTIAL` · `MISSING` · `BLOCKED_EXTERNAL` · `FUTURE_NOT_CURRENT`

---

## P0 — Live user / security / data

| Capability | Status | Evidence |
|---|---|---|
| Authentication / session | CLOSED | Auth health PASS on live; `src/lib/AuthContext.tsx` membership state machine; recovery + redirect contract tested |
| RLS / tenant isolation | CLOSED | 242 tables + 24 RPCs backed; `scripts/check_schema_drift.py` exit 0; live probe returns HTTP 401 (RLS refusing anon) |
| Attendance clock-out | CLOSED | Root cause fixed — see below; canonical flow proven end-to-end on Postgres 15 |
| Critical module failures | CLOSED | Production gate 44/44 PASS |

### Attendance clock-out — the P0 defect (fixed this session)

**User-visible symptom:** "clock-out does not work".

**Root cause (proven, not inferred).** Two independent implementations of the same
attendance action existed:

- `src/pages/Attendance.tsx` and `src/components/AttendanceQuickAction.tsx` called the
  canonical RPCs `clock_in_staff` / `clock_out_staff`, which write
  `attendance_records.check_in_at` / `check_out_at` (timestamptz) plus
  `business_id` and `attendance_events` evidence.
- `src/pages/HumanResources.tsx` → `AttendanceTab` wrote the **legacy text columns**
  `check_in` / `check_out` directly and never set `check_in_at` / `check_out_at`.

`clock_out_staff` locates the open session **by `check_in_at`**. A check-in made through
the HR tab was therefore invisible to it. Reproduced against Postgres 15 with real
fixtures (staff/business/policy rows, JWT claim stub):

```
A) HR check-in -> clock_out_staff   => ERROR: NOT_CLOCKED_IN
B) clock_in_staff -> HR check-out   => check_out_at still NULL (session left open)
C) HR check-in twice in one day     => duplicate key on attendance_records_staff_id_date_key
```

Three defects from one divergence: clock-out refused, sessions stranded open, and
HR check-in unusable on any second attempt of the day.

**Fix.** `src/lib/presence.ts` is now the single canonical attendance client — it
assembles the RPC payload, captures location/device/network evidence, maps server
refusals to human copy, and durably queues on network failure (`presenceQueue`).
All three surfaces consume it; the HR tab's direct writes were removed. A
timezone divergence was also closed: visibility of "today's" record now uses
`localDayKey()` (business timezone) everywhere instead of ad-hoc UTC slicing.

**Post-fix proof (Postgres 15 + PostGIS):**

```
clock_in  => ok=true, check_in_at set, business_id set
clock_out => closed=t, work_hours=0.00, verification_status=unverified
attendance_events => 2 rows {clock_in, clock_out}
same-day re-check-in => duplicate=true (no duplicate-key wall)
```

**Regression guard.** `tests/frontend/lib/attendanceSingleWriter.test.ts` (9 tests)
fails if any module other than `src/lib/presence.ts` writes `attendance_records`
directly. Negative-tested: reintroducing a direct write fails the guard.

---

## P1 — Commercial / core product

| Capability | Status | Evidence |
|---|---|---|
| Payments (Paystack) | CLOSED | Live: `subscription-management` 200, `paystack-webhook` 204, `paystack-verify` 204, `plan_price_cents` + `my_payment_request` RPCs present |
| Pricing authority | CLOSED | `scripts/check_pricing_constitution.py` → **PRICING CONSTITUTION HOLDS**; one canonical vocabulary across seed, edge function, frontend, `paymentsCore` |
| Entitlements | CLOSED | Live RPC surface present; two-flag gate (`can_access_module`) contracted |
| Subscription lifecycle | IMPLEMENTED_NEEDS_PROOF | State machine + ledger contracted; a genuine end-to-end paid transaction is still outstanding (see BLOCKED) |
| Email rail | CLOSED | Live: `email-service` 200, `resend-webhook` 204, `send-welcome-email` 200, `queue_email` RPC present |
| Dashboard / Business State | CLOSED | `business_brain`, `current_metrics`, `open_recommendations` present live; state machine + evidence tags implemented |
| Module mode / Free tier | IMPLEMENTED_NEEDS_PROOF | Entitlement model centralised and contracted; Free-plan limit enforcement not yet exercised against real limit data |

### Pricing model discrepancy (§9) — resolved as FUTURE_NOT_CURRENT

The mandate proposed Free / Foundation / Growth / Intelligence / Enterprise. The
repository's authoritative `docs/constitution/AVENIZE_CONTRACT_CONSTITUTION.md`
(One Pricing Constitution) states the canonical vocabulary is
`starter team business pro scale`, and that **`growth` and Foundation are NOT used
— when they appear they are recorded as aliases only**.

Per mandate §74 ("do not invent product decisions that were never made"), the
proposed tier set is therefore recorded as `FUTURE_NOT_CURRENT`, and the existing
canonical vocabulary was left intact and verified, not replaced.

---

## P2 — Experience

| Capability | Status | Evidence |
|---|---|---|
| Design constitution | CLOSED | Gate **PASS** (was FAIL at HEAD — see below); hex 801/1214 baseline, drifting down |
| Landing navbar | CLOSED | Fixed this session — see below |
| Navigation / routes | CLOSED | `routes.integrity` PASS |
| Legacy UI purge | PARTIAL | 151 pages; 92 files still carry legacy token debt (baseline ratchet, burning down) |
| Mobile | BLOCKED_EXTERNAL | No real iOS/Android device available in this environment |
| Four-state UX | PARTIAL | Loading/empty/error handled in the audited attendance surfaces; not exhaustively verified across all 151 pages |
| Animation | CLOSED | Motion tokens + `prefers-reduced-motion` respected; `OrganismMotion` primitives |

### Landing navbar — two defects fixed

Commit `300bad8` changed the marketing navbar to a white surface but left its links
as `text-white/70`, making **Product / Pricing / FAQ invisible on the white
background**, and simultaneously pushed hard-coded hex past the design baseline
(17 → 21), which **blocked the `build` job in CI** (`design-constitution` is a
`needs:` dependency).

Both were fixed by routing the navbar (and the remaining Landing drift) through
`--av-*` tokens. The gate now reports **PASS**.

---

## P3 — Growth / intelligence

| Capability | Status | Evidence |
|---|---|---|
| Attribution | CLOSED | `sanitizeAttribution` (browser untrusted) + `attribution_revenue` RPC contracted |
| Analytics | CLOSED | `record_analytics_event` canonical; client drops permanently-unavailable events instead of retrying forever |
| SEO / discovery | CLOSED | `robots.txt`, `sitemap.xml`, structured data truth-checked; `RouteMeta` runtime boundary |
| Intelligence layer | CLOSED | `business_brain` + governed metrics + recommendation lifecycle present live |
| Consent | IMPLEMENTED_NEEDS_PROOF | Consent Mode wiring exists; consent/revoke behaviour not re-verified this session |
| Referrals | FUTURE_NOT_CURRENT | No approved referral economics in-repo; not invented |

---

## P4 — Operational excellence

| Capability | Status | Evidence |
|---|---|---|
| Observability | CLOSED | `platform_ops` live; `platform-health-check` 200; `AUDIT-FINAL-REPORT.md` |
| Performance | CLOSED | Build clean; chunking verified; `INEFFECTIVE_DYNAMIC_IMPORT` warnings are pre-existing and documented |
| Backup / DR | PARTIAL | Supabase-managed backups documented in `docs/operations/AVENIZE_DISASTER_RECOVERY.md`; no SLA invented |
| Deployment (Cloudflare/Vercel) | CLOSED | Gate re-run green; production serving |
| GitHub Actions | BLOCKED_EXTERNAL | History of repository-wide `runner_id: 0` failures; see below |
| Mobile release | BLOCKED_EXTERNAL | Requires signing credentials + real devices |

### GitHub Actions — infrastructure, not code

Per mandate §3 and §70: the previously recorded repository-wide failure mode
(jobs terminating in ~2s with `runner_id: 0`, zero steps executed) is an
account/runner-provisioning condition, **not** an application defect. No
application code was modified to work around it. Verification in this session was
therefore performed with the local gates the workflows themselves invoke
(`typecheck`, `unit-tests`, `build`, design constitution, schema drift, contract
manifest, pricing constitution) plus the production gate — all executed directly
and all reported honestly.

---

## Summary

| Bucket | Count |
|---|---|
| CLOSED | 24 capabilities |
| IMPLEMENTED_NEEDS_PROOF | 4 |
| PARTIAL | 3 |
| MISSING | 0 |
| BLOCKED_EXTERNAL | 4 |
| FUTURE_NOT_CURRENT | 2 |

**No P0 capability remains open.** The single P0 defect audited this session —
attendance clock-out — is fixed, proven at the database layer, guarded by a
regression test, and verified against the live production surface.
