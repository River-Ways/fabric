# Avenize REA-assisted advertising-readiness pilot

Status: **pilot proposal; not a readiness certification**

## Goal

Use [REA (Reverse Engineer Anything)](https://github.com/morluto/rea) as an optional investigation aid to understand selected application behavior, gather evidence, and compare it with Avenize's existing implementation and tests. Keep Avenize's current architecture and use free tooling where practical.

REA is an MCP investigation tool, not a security certification product. Its usefulness depends on the target and available analysis providers. Do not assume it can inspect every part of a standard web application.

## Hard boundaries

- Keep the current advertising decision **NO-GO** until the authoritative readiness ledger says every mandatory gate has passed with evidence.
- This pilot does not lift the release freeze, authorize production writes, or authorize database migrations, deployments, billing changes, paid services, or changes to GitHub Actions billing/settings.
- Do not connect REA to production credentials, secrets, customer data, or private user sessions. Never paste credentials or tokens into prompts or reports.
- Start with source and configuration review plus local/staging behavior that the owner has authorized. Do not probe third-party apps or systems without authorization.
- Do not add REA as an Avenize runtime dependency. Run it as a developer/agent tool only, and review setup changes before accepting them.
- Do not copy proprietary source, branding, or assets from reference products. Record behavioral patterns and implement independently.
- Treat REA findings as hypotheses until independently reproduced and verified by Avenize tests or other evidence.

## Pilot sequence

### 1. Confirm the environment

1. Confirm the checked-out repository is `akinsify00511-cpu/fabric`, the branch and commit are recorded, and the working tree is clean.
2. Read the latest authoritative release/readiness ledger and current freeze instructions. Do not infer status from an old chat or an older report.
3. Check the local Node.js version. REA currently documents support for Node.js 22.x (at least 22.19), 24.x (at least 24.11), or 26+, with npm. If the available environment does not meet this, stop and report the blocker rather than changing shared machine configuration.
4. Check whether REA is already configured in the approved development agent. If not, propose the documented `npx rea-agents setup` command for an owner-approved developer environment; inspect its proposed changes and back up existing agent configuration before approving. Do not run it automatically in CI or production.

### 2. Pick a small, high-value scope

Audit these flows in order, using only local fixtures or approved staging data:

1. Sign-up/sign-in and organization onboarding.
2. Tenant isolation, membership and role authorization, especially Supabase RLS.
3. Subscription entitlement and Paystack checkout/return/webhook behavior.
4. Data export boundaries and error handling.
5. Critical-path reliability and production smoke checks.

For each flow, identify the expected behavior, trace the relevant code/configuration, and use REA only where its supported analysis tools add evidence. Cross-check all conclusions against the actual Avenize source, migrations, existing tests, and current production evidence. Do not use REA output alone to claim a security issue is fixed or a flow passes.

### 3. Produce one gap ledger

For every check record:

- ID and requirement.
- Status: `PASS`, `FAIL`, `BLOCKED`, or `NOT VERIFIED`.
- Evidence: exact file/line, test name and result, sanitized log, or approved runtime observation.
- Whether the evidence is static analysis, local test, staging test, or production observation.
- Impact and minimal next action.
- Whether owner approval or a prerequisite is required.

Do not count skipped, unexecuted, mocked-only, or runner-blocked tests as passes. Distinguish GitHub Actions infrastructure failures from application failures.

### 4. Fix and verify

- First deliver the gap ledger; do not make production changes.
- Propose minimal, reviewable fixes on a dedicated branch and use a pull request.
- Follow the current release freeze and repository governance. If the freeze or a mandatory owner prerequisite blocks a fix, stop at the evidence-backed proposal.
- Run available local checks and relevant security tests. If GitHub-hosted runners are unavailable, use the approved local/self-hosted route where safe; do not change billing or weaken checks.
- Report exact commands, results, commit/PR links, and unverified areas.

## Mandatory advertising GO gates

REA findings supplement, but do not replace, these gates:

- Critical user journeys pass end to end.
- Authentication, authorization, tenant isolation and Supabase RLS have evidence-backed verification.
- Paystack checkout, signed webhook processing, subscription state and access entitlements are verified.
- A database backup/recovery path is demonstrated and reconciliation evidence is recorded.
- Build, migrations, security checks and production smoke tests are verified.
- Customer-facing pricing, contact/support, privacy and applicable legal disclosures are reviewed.
- Landing pages, analytics and consent requirements are checked for the intended advertising channels.

Any mandatory gate that is failed, blocked, or not verified keeps the decision at **NO-GO**.

## Final report format

1. Current branch/commit and authoritative ledger reference.
2. Scope actually inspected and REA version/setup status.
3. Findings grouped by PASS / FAIL / BLOCKED / NOT VERIFIED.
4. Changes proposed or made, with tests and PR links.
5. Owner-only prerequisites, each with one precise action.
6. Final GO/NO-GO recommendation and evidence for each mandatory gate.
