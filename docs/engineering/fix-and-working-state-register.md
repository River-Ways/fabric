# Fix and Working-State Register

Last reviewed: 2026-12-15 11:10 WAT
Repository: `River-Ways/fabric`
Tracking PR: #939 — https://github.com/River-Ways/fabric/pull/939
Branch: `fix/ci-release-gates-20261209`
Reviewed source/evidence baseline: `04c00f674ddb81432d29ec79a4a6c8cdd7c187ad` (a register-only update follows; re-run required on the resulting PR head)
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


## 7. Verification update — 2026-12-15

**Evidence baseline SHA:** `04c00f674ddb81432d29ec79a4a6c8cdd7c187ad` on this branch. The documentation update itself creates a newer head; do not claim the newer head certified until its checks complete.

### 7.1 Verified on the evidence baseline

| Area | Exact evidence | Result / boundary |
|---|---|---|
| Unit suite | Operationalization run 49525216091, job 152474975621 | **163 test files passed; 1,468 tests passed.** Includes the offline presence queue regression. |
| Database migration replay | CI run 49525215902, job 152474940683 | **Migrations Apply Clean — success.** Fresh replay only; not a production migration. |
| Edge Functions | CI run 49525215902, job 152474941169 | **Type check — success.** |
| UX gate | CI run 49525215902, job 152474941232 | **Success.** |
| Browser E2E | CI run 49525215902, job 152476827639 | **Playwright E2E — success.** |
| Launch performance | Run 49525215677, job 152474890682 | **Success.** The preview server now starts using the Vite preview command. |
| 20-point launch security | Run 49525215856, job 152474892250 | **Success.** Static audit only; does not prove live production configuration. |
| ASAL-5 static gate | Run 49525215835, job 152474893116 | **Success.** Secret scan inspected 612 files; static ASAL-5 contract suite passed. |
| Semgrep | Run 49525215951, job 152474891970 | **412 rules / 1,553 files / 0 findings.** |
| Gitleaks | Security run 49525215838, job 152474897425 | 50 findings; **50 exact-fingerprint allowlisted**, 0 unreviewed, 0 report errors. |
| TruffleHog | Security run 49525215838, job 152474897797 | 17 unverified findings; **0 verified, 17 exact-fingerprint allowlisted, 0 unreviewed**. The sanitized report identifies test fixtures and placeholder documentation examples, not production credentials. |
| MobSF | Security run 49525215838, job 152474897063 | **Scan gate success.** Seven client-side role/entitlement warnings remain; keep server-side authorization and negative-RPC tests in the security register. |
| CodeQL | Security run 49525215838, job 152474897453 | **Success.** |
| OpenSSF Scorecard | Security run 49525215838, job 152474897641 | **Success.** |
| Dependency Review and npm high/critical audit | Security run 49525215838, jobs 152474898112 and 152474897390 | **Both success.** |
| Cloudflare PR preview | Run 49525215988, job 152474903632 | **BLOCKED / failed preflight:** `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` are absent. No placeholder values were inserted. |

### 7.2 Fixes made and verified

| ID | Root cause | Change | Evidence |
|---|---|---|---|
| F-015 | Offline queue accepted persisted attendance/field-visit actions without a valid UUID idempotency key. | `presenceQueue.ts` now rejects malformed or missing `payload.p_client_event_id` values before replay; tests cover missing and malformed IDs. | Unit suite passed 1,468/1,468 on evidence baseline SHA. |
| F-016 | A failing localStorage mock implementation leaked between presence-queue tests and caused a false QuotaExceededError in later fixtures. | Create a fresh storage mock for each test. | Unit suite passed 1,468/1,468 on evidence baseline SHA. |
| F-017 | Android manifest scanner treated the app as vulnerable to task hijacking and backup exposure. | PR #939 sets explicit target SDK/task-affinity controls and disables backup; the MobSF blocking manifest findings are gone. | MobSF scan gate passed; seven client-side authorization warnings remain. |
| F-018 | Security scans had no evidence-safe process for classifying known synthetic findings. | Exact-fingerprint allowlists and sanitized reports now distinguish reviewed test/documentation fixtures from unreviewed findings. | Gitleaks 50/50 and TruffleHog 17/17 exact-allowlisted; zero unreviewed findings on this branch. |

### 7.3 Remaining blockers — do not mark the product ready

1. **Preview configuration:** Cloudflare PR preview cannot build a connected app until the approved Supabase project URL and publishable/anon key are configured in the protected build environment. Never substitute a fake project URL or key.
2. **Production observation:** a separate probe on PR #951 was blocked by Cloudflare Managed Challenge (HTTP 403). This is not evidence that headers are missing, and it is not a pass. An authorized verification path is still required.
3. **Native build:** native signed artifacts and real-device acceptance remain separate from the web Customer One path; no signing credentials or store release are certified here.
4. **Ads Gate:** PR #951's readiness artifact reports **NO-GO: SOURCE GATE FAILURE** (11 pass, 1 fail, 3 blocked, 5 notes). The fail is free self-hosted certification workflow wiring; blocked items are live Cloudflare HTTP verification, a real production payment/revenue-attribution lifecycle, and successful GitHub Actions execution. Native store readiness is explicitly deferred from the web paid-acquisition gate.
5. **Client-side authorization warnings:** MobSF still identifies seven UI-side role/entitlement branches. Verify corresponding RLS/RPC authorization and negative tests; UI checks alone are not authorization.
6. **Production payment, email delivery and customer data:** no real payment settlement/attribution, mailbox delivery/bounce/retry, or live Customer One data journey is certified by these checks.

### 7.4 PR consolidation order

- **PR #939** is the current security/CI foundation candidate. On the evidence baseline above, migrations, unit tests, E2E, UX, performance, static launch security, Semgrep, Gitleaks, TruffleHog, MobSF, CodeQL and dependency checks passed. Its Cloudflare preview remains blocked by missing approved Supabase build configuration.
- **PR #951** is a separate P0 invitation/signing/booking hardening candidate (27 files). It overlaps PR #939 in 13 files and has 14 unique files. Its current checks still show 77 Semgrep findings, blocking MobSF manifest findings, raw Gitleaks/TruffleHog failures, and the preview-script mismatch because it does not yet contain PR #939's fixes. Preserve its unique signup, signing, email-dispatch and database hardening work; rebase/reconcile it after the foundation branch is integrated.
- **PR #944** overlaps PR #939 in 39 files and PR #951 in 12 files. It contains 15 files unique to those two candidates, including useful login redirect/passkey/tool-access work. It also duplicates the public-booking availability migration in PR #943 and carries a later `link_entities` closure. Keep one canonical migration/function definition; do not merge the overlapping candidates independently.
- PR #951 now contains a targeted exclusion/verification fix for the final tenant-RPC migration so the internal `link_entities` event-bus caller is not overwritten by the generic browser membership guard. Verify this on a fresh database replay after consolidation.

**No PR was merged. No production deployment, route change, secret write, live migration, payment action or customer-data write was performed.**


## 8. Latest PR #939 revalidation — 2026-12-16

**Current PR head:** `efe80ed5a3aa9286563ba4a6c032a2667c429099`

GitHub check-run snapshot for this exact head: **23 success, 3 failure, 1 neutral, 3 skipped**. No checks were still running at the time of inspection.

| Failed check | Evidence | Classification | Required next action |
|---|---|---|---|
| Cloudflare Workers Builds: `fabric` | Cloudflare check run links to build `90784c79-5fa5-4ff4-94bf-c423cb5eaa95` for Worker `fabric`. The GitHub check does not expose the build log in its annotation payload. | **Unresolved infrastructure/build failure**; do not infer the cause from the label alone. | Inspect the linked Cloudflare build log and correlate its source commit before changing the Worker build configuration. No retry or deployment was initiated. |
| Android native build | Run `49526606205`, job `152479682486`. Gradle/native build reached the artifact verification stage; verifier failed because `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` were empty, and the artifact would contain the placeholder project fallback. | **Configuration blocker / fail-closed safeguard**, not a Gradle compile failure. | Supply the approved project URL and publishable/anon key through the protected CI environment; never use placeholder values. |
| iOS native build | Run `49526606205`, job `152479682042`. Xcode/native build reached artifact verification; verifier failed for the same two missing build-time variables and placeholder fallback. | **Configuration blocker / fail-closed safeguard**, not an Xcode compile failure. | Same protected CI configuration dependency. Native builds remain uncertified until rerun. |
| Cloudflare PR preview | Run `49526606081`, job `152479673103`. Deploy preflight reports both variables absent. | **Configuration blocker / fail-closed safeguard**. | Configure the approved values in the preview build environment, then rerun. |

The accessible-button-name message seen in the UX job log is emitted by the deliberate negative-control test; it is expected test output, not a separate failed check. The UX test job itself passed.

**Current conclusion:** the PR #939 source and test suite are materially healthier than earlier snapshots, but the PR is not certified. The latest failures are one unresolved Cloudflare Worker build and three build-environment configuration failures. The source SHA evidence in section 7 remains the basis for the 1,468-test and security results; the current PR head must be rerun after any code/configuration changes.

**No CI secrets were read or changed, no production Worker build was retried, and no native or web artifact was released.**
