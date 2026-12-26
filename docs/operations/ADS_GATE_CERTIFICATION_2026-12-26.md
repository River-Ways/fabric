# Ads Gate Engineering Certification — 2026-12-26

**Verdict: NOT CERTIFIED — NO-GO: EXTERNAL EVIDENCE REQUIRED.**

This report applies the highest evidence standard used by the repository:
a gate passes only when a named check executes and returns success. A workflow
file or a source pattern is not execution evidence. Missing external evidence
stays `BLOCKED` and keeps the ads gate fail-closed. No check was suppressed,
weakened, or converted into a pass.

**Code under test:** `f042601d` on `fix/csp-inline-scripts-deploy-20261226`
(build and source gates also run on `1797ed71`; the later commit only changes
the ads gate and production evidence workflow wiring).

## Evidence executed on 2026-12-26

| Check | Command | Observed result |
| --- | --- | --- |
| Ads readiness gate (local) | `npm run avenize:ads-readiness` | 10 PASS, 0 FAIL, 2 BLOCKED, 9 NOTE; exit 2 (`NO-GO: EXTERNAL EVIDENCE REQUIRED`) |
| Ads readiness gate (GitHub Actions run `51945777010` on `cd54183c`) | `Fail-closed acquisition source gate` | 9 PASS, 0 FAIL, 3 BLOCKED; exit 2 (`NO-GO: EXTERNAL EVIDENCE REQUIRED`) |
| Live Cloudflare production verification (local connection) | `VERIFY_CLOUDFLARE_LIVE=1 node scripts/verify-cloudflare-production.mjs` | 38/38 checks passing, 1 non-blocking note; exit 0 |
| Localization catalog | `node scripts/localization-catalog-gate.mjs` | Passed |
| Localization formatting | `node scripts/localization-format-gate.mjs` | Passed |
| Compromised-password tests | `npx vitest run tests/frontend/lib/passwordSecurity.test.ts` | 3/3 tests passed |
| Typecheck | `npm run typecheck` | Passed |
| Lint | `npm run lint` | 0 errors, 1115 warnings |
| Production build and static security | `npm run build` | Passed, including secret scan, ASAL-5 static gate, payment/invitation/campaign/email/currency audits, dependency integrity and Vite build |
| Webhook SSRF unit tests | `npx vitest run tests/security/outbound-webhook-url.test.ts` | 4/4 tests passed |
| Browser-storage audit | `node scripts/security/audit-browser-storage.mjs` | Passed |
| Public-surface audit | `node scripts/security/audit-public-surface.mjs` | Passed |
| Webhook-egress audit | `node scripts/security/audit-webhook-egress.mjs` | Passed |

## Gate hardening applied

`scripts/ads-readiness-gate.mjs` now runs the localization gates and the
compromised-password tests instead of only checking that files exist. Workflow
installation is reported as a `NOTE`, not a `PASS`. The production evidence and
production browser certification workflows now use the repository's existing
`VITE_SUPABASE_*` secrets when the legacy `SUPABASE_*` secret names are absent.

## Blocking evidence — not certified

1. **Live Cloudflare verification from the CI runner.** The local connection passed all 38 checks, but the GitHub Actions run `51945777010` reported the live probe as externally blocked by Cloudflare account settings. A local pass does not replace CI-run evidence.
2. **Production payment lifecycle and revenue attribution.** No controlled
   production payment has been completed through provider verification,
   webhook settlement, payment ledger, active entitlement and attributed
   revenue. `E2E_EMAIL` and `E2E_PASSWORD` are not configured as repository
   secrets, so the init-only lane cannot start with a retained E2E account.
   No payment was initiated during this certification.
3. **Executed release-critical certification.** The latest observed `main` runs
   are not successful evidence: Free CI Proof is cancelled, Runner Smoke failed,
   and the latest Free Security Certification run failed. Production Browser
   Certification, Performance Certification and Production Evidence have no
   successful observed run on `main`.
4. **Authenticated production funnel.** The signup → business creation → RLS
   journey has not been executed for this certification. The workflow now has
   the correct secret fallback, but running it creates and cleans up disposable
   production test records and requires owner approval.
5. **Free security certification lane.** The latest `main` run failed. Secret
   history and fixture findings must be resolved or formally reviewed through
   the repository's evidence process; they are not waived here.

## Certification rule

Certified paid acquisition requires all five blockers to close with raw,
artifact-backed evidence on the authorized production path. Until then the
repository must keep `npm run avenize:ads-readiness` at `NO-GO` and must not
treat source fixes, workflow installation or local tests as a paid-ads launch
certificate.
