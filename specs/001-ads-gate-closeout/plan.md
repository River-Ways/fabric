# Implementation Plan: Ads Gate Closeout

## 1. Approach

Brownfield-first. Inspect the current implementation and evidence before changing code. Preserve existing contracts and limit changes to verified gaps. Separate repository verification from live production verification.

## 2. Repository context to inspect

- `AGENTS.md` and `CLAUDE.md`.
- Cloudflare Worker entrypoint, `wrangler.jsonc`, response-header/CSP configuration, and release documentation.
- Ads readiness and telemetry scripts, including `scripts/ads-readiness-gate.mjs`, production telemetry checks, and security gates.
- Consent/privacy components, analytics/tag-manager initialization, conversion event producers, and signup/onboarding routes.
- Existing unit, browser, security, and production-journey tests.
- Existing Ads Gate reports, issue/PR evidence, and current CI results.

## 3. Work phases

### Phase A — Establish baseline (read-only)
1. Record branch and commit under review.
2. Map relevant files and integration owners.
3. Run or inspect existing non-production checks where available.
4. Capture known failures separately from unavailable checks.
5. Produce a requirement-to-evidence matrix before proposing code changes.

### Phase B — Specify and resolve policy
1. Confirm the approved consent model and event ownership.
2. Confirm minimum CSP requirements from actual runtime requests and response headers.
3. Document expected behavior for optional dependency failures.
4. Resolve ambiguities before changing tracking or security configuration.

### Phase C — Implement verified gaps
1. Make the smallest scoped code/configuration changes.
2. Add regression tests, including negative controls and failure-path tests.
3. Avoid unrelated refactors and dependency additions.
4. Keep production operations outside the change set.

### Phase D — Verify independently
1. Run focused unit and integration tests.
2. Run relevant security gates and build/type checks.
3. Run browser signup/onboarding and consent journeys in an authorized test environment.
4. Have an independent reviewer inspect the diff and evidence.
5. Reconcile each FR against test output and code references.

### Phase E — Closeout
1. Run convergence against this specification.
2. List pass/fail/blocked/not-run for each requirement.
3. Provide a release recommendation and remaining risks.
4. Request separate approval before any production action.

## 4. Security and privacy considerations

- Do not add wildcard CSP sources or broad unsafe directives as a shortcut.
- Do not expose secrets or personal data in logs, fixtures, or evidence.
- Treat consent defaults and stored choices as privacy-sensitive behavior.
- Verify that telemetry failure cannot block core signup or leak tenant data.
- Any change to payment, subscription, or tenant authorization contracts is out of scope and requires a separate specification.

## 5. Verification strategy

| Layer | Evidence expected |
|---|---|
| Static/config | CSP and integration inventory; config validation |
| Unit | Consent transitions, event ownership/deduplication, failure handling |
| Integration | Script/telemetry initialization and server response policy |
| Browser | Consent, signup, onboarding, optional dependency failure |
| Security | CSP regression, secret scan, tenant boundary where applicable |
| Build/CI | Actual command output and CI run identifiers |
| Live | Explicitly authorized production observations only |

## 6. Risks and open decisions

- Actual production response headers may differ from repository configuration.
- Browser extensions, network policy, and third-party availability can affect telemetry observations.
- Existing analytics tags may be owned by different business workflows; removal requires impact analysis.
- Production verification may be unavailable without approved access. This must not be represented as a pass.
