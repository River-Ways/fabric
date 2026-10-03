# Avenize Free Release Certification

Updated 2026-10-03.

This battery uses free/open-source GitHub tooling and does not add production runtime dependencies.

## Automated certification lanes

| Lane | Tooling | Trigger | Evidence |
|---|---|---|---|
| Source security | CodeQL + Semgrep | push/PR | SARIF/checks |
| Secrets | Gitleaks + TruffleHog | push/PR | failed checks |
| Supply chain | Dependency Review + npm audit + OpenSSF Scorecard | PR/scheduled | checks/artifact |
| Mobile source | MobSFscan | push/PR | JSON artifact |
| Web adversarial | OWASP ZAP + Nuclei | authorized manual run | scan artifacts |
| Production browser | Playwright | authorized manual run | Playwright report |
| Android UI | Maestro + emulator | manual run | workflow result |
| Performance | k6 | authorized manual run | thresholds + logs |

## Production evidence still required

The tooling is intentionally fail-closed around evidence it cannot manufacture:

1. GitHub Actions must produce a successful runner-smoke execution.
2. `app.avenize.com` must be reachable through the authoritative Cloudflare path without an unresolved challenge blocker.
3. Production authentication/RLS must pass using dedicated E2E credentials.
4. A controlled Paystack transaction must complete and prove ledger -> subscription -> entitlement -> attribution.
5. Signed Android and iOS artifacts must be built successfully.
6. Android and iOS critical paths must be accepted on real devices.
7. The final `npm run avenize:ads-readiness` gate must report no source failures and all external evidence gates closed.

## Manual workflow order

1. `Avenize Runner Smoke`
2. `Avenize Free Security Certification`
3. `Avenize Free Adversarial Security Battery` with an explicitly authorized target
4. `Avenize Production Browser Certification`
5. `Avenize Mobile Maestro Certification`
6. `Avenize Mobile Signed Release`
7. `Avenize Performance Certification`
8. `Avenize Production Evidence Gates`
9. `npm run avenize:ads-readiness`

Do not treat a workflow file existing as proof that the workflow has executed successfully. The GitHub run and its artifacts are the evidence.
