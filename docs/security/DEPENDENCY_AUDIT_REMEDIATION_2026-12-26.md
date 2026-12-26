# Dependency audit remediation — 2026-12-26

## Changes

- Removed the unused `vercel` CLI package from application development dependencies. The `fabric` project deploys through Vercel's Git integration; no repository script or application source imported the CLI. This does not change the Vercel Hobby plan or production deployment configuration.
- Added an npm override for `rimraf@6.1.6`, resolving the affected `glob` and `minimatch` dependency chain.
- Committed the generated, reconciled lockfile in commit `605fb32955171af3cf5c46c8ee4da737b20cc281`.

## Verification evidence

- GitHub Actions workflow run: `51994220600` — Avenize Free Adversarial Security Battery.
- Production dependency audit: 0 vulnerabilities.
- Full dependency audit, including development dependencies: 0 total vulnerabilities (0 low, 0 moderate, 0 high, 0 critical).
- The zero-vulnerability result was generated from the patched lockfile candidate that was then committed as `package-lock.json`. The next full CI run must independently re-verify the committed lockfile.

## Scope and safeguards

No production environment variables, secrets, customer data, payment settings, DNS records, or production deployments were changed. No paid Vercel plan was enabled.
