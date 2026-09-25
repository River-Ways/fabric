# Avenize AI Development Contract

Avenize is a production Business OS. AI agents are contributors, not authorities. The repository, tests, production evidence, and explicit product/security constitutions are the source of truth.

## Mission
Keep Avenize operational. A task is not complete because code was written or a local test passed. It is complete only when the change is implemented, verified, and its production impact is understood.

## Non-negotiables
1. Read the relevant repository constitution before changing code.
2. Inspect the current branch, main, existing implementation, and related tests before proposing a fix.
3. Prefer small, reversible changes. Do not rewrite unrelated code.
4. Never invent production evidence. Distinguish LOCAL, CI, PREVIEW, and PRODUCTION evidence.
5. Never bypass Cloudflare, auth, RLS, payment-provider, or other security controls merely to make a test green.
6. Do not change secrets, billing, production data, or destructive database state without explicit authorization and a documented reason.
7. Preserve canonical business vocabulary and existing authoritative contracts; search for competing legacy implementations before adding another one.
8. Every user-visible flow must have loading, success, error, empty, and offline/blocked behavior where applicable.
9. Mobile is a first-class surface. A desktop pass is not a mobile pass.
10. Do not claim operational readiness until the required gates have actually executed.

## Agent roles
- Architect/Investigator: establishes facts, dependencies, authority, and the smallest safe change.
- Implementer: makes the change and adds regression coverage.
- Reviewer: independently inspects the diff for regressions, duplicated authority, security issues, and scope creep.
- Browser QA: verifies real user journeys with Playwright/agent-browser.
- Production verifier: verifies the deployed host/revision and records external blockers without bypassing controls.
- Release operator: promotes only changes whose required gates are green and whose evidence is reproducible.

One agent may perform several roles, but the evidence obligations do not disappear.

## Completion protocol
1. Inspect source and current production/deployment state.
2. Identify the authoritative writer/reader/configuration.
3. Implement the smallest complete change.
4. Add or update regression tests.
5. Run typecheck, unit tests, build, and applicable constitution/gate checks.
6. Run browser verification for affected user journeys.
7. Verify deployment/revision when the environment is reachable.
8. Record blockers as BLOCKED_EXTERNAL rather than converting them into false green results.
9. Report changed files, commit/PR, tests, browser evidence, deployment evidence, and remaining blockers.

## Definition of operational
Operational means the relevant path works for a real user in the intended environment, not merely that the source compiles. A production gate blocked by an external security challenge, unavailable CI runner, missing provider configuration, or unverified payment path remains blocked until independently verified.

## Tool neutrality
Use whichever development tool is appropriate — Cursor, Lovable, Claude Code, Codex, Copilot, OpenHands, browser agents, Supabase tooling, or Vercel tooling. Tools may differ; repository contracts and evidence requirements do not.
