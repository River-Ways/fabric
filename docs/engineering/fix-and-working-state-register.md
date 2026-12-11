# Fix and Working-State Register

Last reviewed: 2026-12-11 07:59 WAT
Repository: `River-Ways/fabric`
Tracking PR: #939 — https://github.com/River-Ways/fabric/pull/939
Branch: `fix/ci-release-gates-20261209`
Reviewed head: `bf1102dcb3f0cd6ef7d624a113e70af2df8307c3`
PR state: open, draft, unmerged. No production deployment or production write is authorized by this register.

## Status definitions

- **VERIFIED WORKING** — behavior passed a relevant test or independent runtime check on the reviewed exact SHA. State the evidence and scope.
- **IMPLEMENTED / VERIFY PENDING** — code change is present, but exact-SHA test/runtime evidence is incomplete.
- **IN PROGRESS** — verification is actively running.
- **QUEUED** — exact-SHA check has not started.
- **KNOWN FAILURE / INVESTIGATE** — a concrete failure or scanner finding exists; confirm whether it reproduces on the reviewed head.
- **BLOCKED / NOT OBSERVED** — cannot be proven without external configuration, access, or real-world transaction evidence.

A green structural check does not prove the end-to-end user journey. A successful preview build does not prove a live production route. Never promote a status without exact-SHA evidence.

## 1. Verified working on reviewed head

| Area | Evidence | Scope / limitation |
|---|---|---|
| Dependency Review | GitHub Actions run 48732607012, commit `bf1102d`, conclusion `success` | Dependency policy check only; not a complete application certification. |
| Agent Harness Gate | GitHub Actions run 48732606805, commit `bf1102d`, conclusion `success` | Agent harness gate only; not runtime product behavior. |

**Verified end-to-end product journeys:** none certified by the current evidence snapshot.

## 2. Implemented; exact-head verification pending

The following change groups are described in PR #939 and are present in its reviewed change set. Treat them as implemented, not yet proven operational, until the named tests and journeys pass on the reviewed SHA.

| ID | Component / change group | What was changed | Required proof before VERIFIED WORKING |
|---|---|---|---|
| F-001 | Invitation confirmation and onboarding | Callback token capture, auth session restoration, MFA enforcement, typed `accept_invite` RPC helper, membership refresh, token URL scrubbing | Unit tests plus browser journey: invite → confirm → MFA → accepted workspace; verify session and membership persistence. |
| F-002 | Dependency and browser-storage security | DOMPurify / React Router advisory-floor upgrades; credential storage audit; consent preference classification | Exact-head dependency audit, unit tests, browser storage inspection. |
| F-003 | Android app boundary | Target SDK alignment, launcher task-affinity hardening, backup disabled | Android manifest tests and configured native build/device smoke. |
| F-004 | CI workflow and secret handling | SHA-pinned actions, pinned Nuclei install, workflow credential removal, safe environment passing, Dependabot cooldown | Exact-head CI, workflow lint/security scan, inspect generated job environment and logs for secret leakage. |
| F-005 | Webhook egress / SSRF protection | HTTPS-only allowlisted outbound client; DNS, redirect, port, IP and request/response bounds | Unit tests plus controlled negative/positive egress tests; review current CodeQL findings. |
| F-006 | Acquisition evidence gate | Exact-SHA CircleCI evidence sequencing and protected-main reachability checks | Adversarial workflow tests and successful exact-SHA CircleCI evidence on protected main. |
| F-007 | Database event-bus authorization | Ordered migration restores trusted internal no-JWT writer while retaining browser membership checks and restrictive grants | Fresh database replay, grant/function-body assertions, cross-module journey matrix on exact head. |
| F-008 | Generated contracts and governance | Regenerated production contract/integrity seed, migration origin, governance/RPC/schema manifests, source-only lint fixes | Regeneration is clean and deterministic; schema/contract/governance checks pass. |
| F-009 | Public booking security and tenant isolation | Single boundary migration, restrictive anonymous grants, tenant-scoped service reads, published-business resolution, stale-state clearing | Fresh migration replay; anonymous/authenticated cross-tenant tests; real public booking browser journey. |
| F-010 | Booking time and availability | Business IANA timezone, local-day half-open range, interval overlap, DST handling and Lagos fallback | Unit tests for Nigeria dates, DST boundaries, overlap edges and invalid timezone; browser availability journey. |
| F-011 | Backendless marketing and Supabase boundary | Narrow missing-config preview diagnostic; placeholder-host blocking; safe admin result; transport rejects absent backend config | Marketing preview smoke, placeholder-host negative test, configured and unconfigured app smoke. |
| F-012 | Installable web app / download | Responsive /download guide, real PWA/Apple icon assets, orientation support, cache refresh and install contract | Exact-head PWA tests, install smoke on Android/iOS/desktop, service-worker update/offline test. |
| F-013 | Brand and public metadata | Canonical “The Avenue for Business” line restored in public/structured metadata | Brand constitution and rendered metadata check. |
| F-014 | Timer persistence feedback | User-visible error when browser storage blocks timer settings persistence | Unit/UI test and browser storage-denial scenario. |

## 3. Current exact-head checks

Reviewed SHA: `bf1102dcb3f0cd6ef7d624a113e70af2df8307c3`.

**Completed PASS**
- Dependency Review — run 48732607012.
- Avenize Agent Harness Gate — run 48732606805.

**In progress**
- Avenize Launch Performance — run 48732606986.
- Avenize Launch Security — run 48732606944.
- Capability Foundation Gate — run 48732606828.

**Queued**
- Avenize Chain Verification — 48732606961.
- CodeQL — 48732607087.
- Standalone Feature Completeness Gate — 48732607067.
- Avenize Free Adversarial Security Battery — 48732607214.
- Avenize Brand Constitution — 48732607166.
- Avenize Operationalization — 48732607646.
- Avenize Store Readiness — 48732606903.
- Avenize Free Security Certification — 48732607239.
- ASAL-5 Security Gate — 48732607206.
- CI — 48732607110.
- Avenize Mobile Native Build — 48732607422.
- Avenize Cloudflare PR Preview — 48732606829.
- UX Tests — 48732606852.
- Schema Drift Check — 48732606803.

These statuses are a snapshot, not a final verdict. Refresh them against the same SHA before closing any item.

## 4. Known failures / suspects requiring triage

| ID | Finding | Current treatment |
|---|---|---|
| S-001 | CodeQL reported syntax errors in `scripts/security/audit-webhook-egress.mjs` and `src/lib/publicBookingDate.ts` in a scan/comment at 2026-12-11 05:16 UTC. | High-priority suspect. Recheck current-head CodeQL; if still present, fix before certifying F-005/F-010. Do not assume an earlier scanner finding is fixed merely because a newer run is queued. |
| S-002 | Cloudflare bot reported a failed `fabric` build for commit `82a58fc` and a separate successful `avenize` preview build with no preview URL. | Different worker/commit evidence; do not treat either as proof that the current PR head is deployed or that production works. Inspect exact build logs if the failure remains relevant. |
| S-003 | Prior PR description reported live Cloudflare probes blocked by production Managed Challenge. | External verification remains blocked until an authorized test path is available. |
| S-004 | Real production payment lifecycle and revenue attribution have not been evidenced. | Blocked / not observed; do not claim billing works end-to-end. |
| S-005 | Real email sender/provider and mailbox delivery have not been evidenced. | Blocked / not observed; verify delivery, bounce and retry using an authorized test mailbox. |
| S-006 | Mobile native build needs real approved Supabase build values. | Blocked / not observed until configuration is available; no placeholder credentials. |
| S-007 | Historical secret-scan findings require owner-authorized evidence/review. | Do not expose raw secret values; verify fingerprints and remediation state only. |

## 5. Rules for narrowing rogue or broken components

1. Record every defect with a stable ID, affected route/module/file, reproduction steps, expected result, actual result, environment, and exact commit SHA.
2. Link each fix to its regression test and the exact-SHA run that passed.
3. Keep failures separate from missing evidence. “Not tested” is not “broken”; “code changed” is not “working”.
4. When a regression appears, compare the last known-good SHA with the first failing SHA and isolate the smallest changed surface.
5. Verify tenant boundaries, role/permission boundaries, empty/loading/error states, offline/retry behavior, and real-data integrity for affected journeys.
6. No production configuration changes, deployments, migrations, merges, payment actions, or customer-data writes without explicit owner approval.

## 6. Update protocol

For every subsequent quick-win fix, append or update:
- Fix ID and date
- Component / file / route
- Root cause
- Change made and commit SHA
- Regression test added or updated
- Exact test command and result
- Independent validation result
- Production observation (only when authorized)
- Remaining caveat / blocker

Only move an item to **VERIFIED WORKING** when the evidence identifies the exact reviewed SHA and the scope actually tested.
