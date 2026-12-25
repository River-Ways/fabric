# Avenize — Paige PM Pre-Launch Checklist

**Checkpoint:** 2026-12-25  
**Repository:** River-Ways/fabric  
**Working PR:** #1073 — tenant export authority and legacy RPC hardening  
**Checkpoint SHA at time of writing:** 6c250b80b0819401c4be419e6d8dd1176d974ed4

This is an evidence ledger, not a declaration that Avenize is launch-certified. A checklist item is only CLOSED when implementation, relevant automated tests, and required live/operational evidence are all present. Source code, a workflow file, or a passing static scan alone does not prove a production control.

## Status definitions

- **CLOSED** — implementation and required verification evidence exist.
- **IMPLEMENTED — VERIFY** — source/workflow exists; execution or live proof is still required.
- **IN PROGRESS** — a concrete fix or verification run is underway.
- **BLOCKED — EXTERNAL** — requires provider/dashboard/operator access or real production evidence.
- **OPEN** — no adequate evidence in this checkpoint; do not infer completion.

## Checklist

| # | Requested item | Current status | Evidence / closure requirement |
|---:|---|---|---|
| 1 | CI/CD | IMPLEMENTED — VERIFY | GitHub Actions workflows and deployment gates exist. Current PR CI rerun is pending; verify the complete required-check set on the final SHA. No production deploy performed. |
| 2 | Unit tests | IN PROGRESS | Prior run: 1,385 passed, 1 failed in deployContract.test.ts because workflows hard-coded Node. The hard-coded Node pins were corrected to .nvmrc; rerun pending. |
| 3 | Smoke tests | IMPLEMENTED — VERIFY | Smoke/browser workflows exist; complete authenticated production smoke journey still requires a reachable, verified deployment. |
| 4 | Regression tests | IMPLEMENTED — VERIFY | Existing Vitest, database and contract suites run in CI. Final current-head result is pending. |
| 5 | SEO/AEO: sitemap, robots, structured data | IMPLEMENTED — VERIFY | SEO route/build contracts and robots checks exist; verify generated sitemap, robots, canonical/JSON-LD and crawlability on the live custom domain. |
| 6 | Alerting | IMPLEMENTED — VERIFY | Monitoring/alerting work exists in the repository; verify a controlled alert reaches the intended recipient and recovery clears it. |
| 7 | Performance monitoring | IMPLEMENTED — VERIFY | Performance/launch workflows exist; verify production telemetry, thresholds and alert delivery. |
| 8 | Analytics | IMPLEMENTED — VERIFY | Consent-aware analytics/measurement paths exist. V-16 consent tests previously verified denied/withdrawn network behavior; repeat against the exact release bundle and confirm event attribution. |
| 9 | Auth on every endpoint | BLOCKED — EXTERNAL | Security gate still warns on route-by-route authorization and effective production RLS/grants. Complete endpoint inventory plus authenticated/unauthenticated and two-tenant negative tests. |
| 10 | Dependency audit | IMPLEMENTED — VERIFY | Latest supported-platform install audit: 0 affected packages; production dependency audit: 0 vulnerabilities. Full cross-platform lockfile still reports optional-platform adapter findings; retain and review that distinction. |
| 11 | Multiple devices | IMPLEMENTED — VERIFY | Responsive/mobile workflows exist; current device matrix and real-device evidence are not yet certified. |
| 12 | Slow networks | OPEN | Need deterministic throttled-network tests for login, onboarding, core CRUD, uploads, retries, timeouts and offline/reconnect behavior. |
| 13 | Spend caps and billing alerts | BLOCKED — EXTERNAL | Verify provider-level budgets/alerts. Keep Vercel on Free; no paid plan or spend commitment without explicit approval. |
| 14 | Database backup | IMPLEMENTED — VERIFY | Backup workflow exists. Verify an actual successful, recent backup, retention, encryption and access restrictions. |
| 15 | Test a restore | OPEN | A successful isolated restore drill, integrity checks and measured recovery time are required. A backup job alone is insufficient. |
| 16 | Rollback plan | IMPLEMENTED — VERIFY | Release/rollback controls exist. Run a non-production rollback drill and document exact rollback owner, trigger, data/migration compatibility and recovery proof. |
| 17 | Keep secrets out of repo | IMPLEMENTED — VERIFY | Repository hygiene/dependency checks exist and Semgrep passed on a prior head. Require current secret-scanning evidence and verify no active credentials remain exposed in history/artifacts. |
| 18 | Rotate leaked keys | BLOCKED — EXTERNAL | No rotation is claimed. Identify confirmed exposed credentials, rotate at provider, update consumers, revoke old values and verify old credentials fail. |
| 19 | Rate limiting | BLOCKED — EXTERNAL | Security gate still warns on production password/signup/reset throttles. Verify server-side limits, lockout/backoff, abuse tests and provider configuration. |
| 20 | Error tracking | IMPLEMENTED — VERIFY | Error-capture code/tests exist. Verify production exception ingestion, source maps, alert routing and a controlled test event. |
| 21 | Logging | IMPLEMENTED — VERIFY | Logging/telemetry code exists. Verify structured logs, redaction of secrets/PII, correlation IDs, retention and access controls. |
| 22 | Uptime monitoring | IMPLEMENTED — VERIFY | External uptime-monitoring work exists. Verify probes against public app/API paths and a delivered alert/recovery event. |
| 23 | Staging environment | IMPLEMENTED — VERIFY | Staging validation workflow exists. Verify isolated staging domain, Supabase project, email/payment test modes, secrets and no production customer data. |
| 24 | Custom domain and SSL | BLOCKED — EXTERNAL | Acquisition readiness reports live production verification blocked by current edge/DNS path. Verify DNS ownership, certificates, redirects, HSTS and all app/static/API hosts from an external network. |
| 25 | SPF/DKIM/DMARC | OPEN | Verify authoritative DNS records and send authenticated test mail; inspect SPF, DKIM signature alignment, DMARC policy and aggregate reports. |
| 26 | Real 404/500/empty/loading states | IMPLEMENTED — VERIFY | Some route/error/loading contracts exist. Run route-by-route UI checks, including genuine server 404/500 responses, empty states, retry and accessible loading announcements. |
| 27 | Evals | IMPLEMENTED — VERIFY | Agent harness exists. Define and run versioned task-quality, tool-use, refusal, factuality and regression evals against the release model/configuration. |
| 28 | Prompt-injection tests | IMPLEMENTED — VERIFY | Security/agent tests exist; require explicit adversarial eval coverage for retrieved files, web pages, tool outputs, cross-tenant content and instruction hierarchy. |
| 29 | Model API fallback | OPEN | Prove timeout, rate-limit, provider outage and malformed-response behavior; define safe fallback and user-visible degraded state. |
| 30 | Token limits/context overflow | OPEN | Add and test bounded context assembly, truncation/summarization policy, token-budget telemetry and graceful recovery. |
| 31 | Accessibility | IN PROGRESS | CI previously reported accessible-name debt grew. Fix icon-only controls and run automated plus keyboard/screen-reader checks; do not mark closed until the accessibility gate passes. |
| 32 | Privacy policy and terms | IMPLEMENTED — VERIFY | Unsupported claims/contact details were previously removed, but legal review and verified entity/contact/jurisdiction, retention, transfer, refund and cancellation terms remain required. No worldwide compliance certification. |
| 33 | Cookie consent | IMPLEMENTED — VERIFY | Consent-gated analytics/ads implementation exists; V-16 network test passed previously. Re-test exact release bundle, consent persistence, withdrawal and all tags/vendors. |
| 34 | Account/data deletion | IN PROGRESS | Retention planner schedules/blocks eligible requests; destructive deletion is separately controlled and not proven complete. Test end-to-end deletion, downstream processors, backups and audit evidence. |
| 35 | Password reset | IMPLEMENTED — VERIFY | Recovery flow exists; complete live request → email → callback → password change → old-session behavior test remains required. |
| 36 | Email verification | IMPLEMENTED — VERIFY | Historical provider evidence showed confirmed signups; verify current sender authentication, callback allowlist and a fresh end-to-end receipt on the release environment. |
| 37 | OG images and favicon | IMPLEMENTED — VERIFY | Social metadata/build checks and icon assets exist; reconcile the newly uploaded logo assets, verify generated OG/favicon/PWA/native outputs and inspect live cache. |
| 38 | Image optimization | IMPLEMENTED — VERIFY | Build/performance gates exist; verify actual image formats, dimensions, responsive variants, lazy loading and measured page-weight/LCP. |
| 39 | Caching | IMPLEMENTED — VERIFY | Vercel/Cloudflare cache headers and immutable hashed-asset contracts exist; verify live cache-control, invalidation and stale service-worker behavior. |
| 40 | README for future maintainers | OPEN | Confirm the root README documents current architecture, local setup, env names (never values), tests, deploy/rollback, staging, backup/restore, security contacts and operational ownership. |

## Current automated evidence

- **Schema Drift Check:** PASS on the current checkpoint run.
- **Brand Constitution:** PASS on the preceding completed run.
- **Launch Performance:** PASS on the preceding completed run.
- **Dependency Review:** PASS on the preceding completed run.
- **CodeQL:** PASS on the preceding completed run.
- **Semgrep:** PASS on the preceding completed run (0 findings across 1,554 files / 124 rules).
- **Dependency audit:** production 0 vulnerabilities; supported installed platform 0 affected packages; optional cross-platform lockfile findings remain documented above.
- **CI:** current run is queued behind the runner; previous run had 1,385 passing and 1 failing unit test. The failure was traced to Node-version pinning in workflows and corrected; a new complete result is required.
- **Security battery:** NO-GO. Deterministic audit still reports WARNs for effective RLS/grants, endpoint authorization, two-tenant object/export/storage isolation, request schema allowlists, production auth throttling and CAPTCHA configuration. ZAP/Nuclei are skipped while this gate fails.
- **Acquisition readiness:** NO-GO due to two external blockers: live production edge/DNS path and live Vercel production verification.

## Release boundary

This PR is a working verification/fix branch, not a production release. No production migration, customer-data mutation, payment transaction, secret rotation, DNS change, paid hosting upgrade or production deployment is authorized by this checklist. Keep Vercel on Free until paying customers justify a change and the owner explicitly approves it.

## Closure rule

Do not close an item because a file, workflow, policy, test name or dashboard setting exists. Close it only with an exact commit, passing test/run, and (where applicable) production/provider evidence. Record the evidence link, timestamp, environment, test actor and result beside the item.
