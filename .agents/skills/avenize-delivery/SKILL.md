---
name: avenize-delivery
description: Execute Avenize engineering work end-to-end with the smallest complete safe change, regression proof, independent validation and exact-SHA release evidence.
---

# Avenize delivery

Use for implementation, bug fixes, refactors, dependency changes, migration work and release-blocker closure.

## Operating rule

Deliver a verified change, not an audit report. Convert each actionable finding into a patch, regression check and evidence record. Continue through all independently actionable items in scope. Report blockers only when they require unavailable access, a decision or an authorization boundary.

## Before editing

1. Read the relevant Avenize constitution and domain contract. At minimum, read `CLAUDE.md`; for architecture changes read `AVENIZE_CONTRACT_REGISTRY.md` and `AVENIZE_INTELLIGENCE_ARCHITECTURE.md`; for the affected domain read its constitution.
2. Inspect the actual implementation, tests, callers, migrations, generated contracts and workflow. Do not infer current state from an old report.
3. Trace the full call/data path and tenant boundary. Identify the smallest complete blast radius.
4. Check Git status, branch, base SHA and current diff. Never mix unrelated candidate SHAs.
5. State the acceptance condition before coding. Keep the scope narrow.

## Required delivery sequence

1. **Understand:** load verified project context and identify the governing contract.
2. **Specify:** define root-cause hypothesis, affected paths, acceptance criteria and protected boundaries.
3. **Reproduce:** establish the failing behavior or missing outcome; use negative controls when useful.
4. **Implement:** fix the shared root cause with the smallest complete change.
5. **Verify:** run focused checks, then all required checks for the changed surface.
6. **Independently validate:** challenge the diff, tests, failure paths, blast radius and evidence.
7. **Certify:** distinguish source changed, local checks passed, CI actually executed, independent review passed, staging verified and production verified.
8. **Close:** record exact branch/SHA, delivered outcome, blockers and release authorization.

The closeout order is **fix → verify → independently validate → certify → close**.

## Implementation loop

1. Reproduce the defect or demonstrate the missing behavior.
2. Add the smallest useful failing regression test where practical.
3. Fix the root cause once at the correct shared boundary.
4. Update callers, fixtures, generated artifacts and docs that the change actually affects.
5. Run the fastest relevant checks, then the full required checks for the affected surface.
6. Inspect the final diff for accidental changes, secrets, weakened authorization, generated-file drift and unnecessary abstractions.
7. Record exact branch, commit SHA, tree SHA, commands, exit codes and concise results.

Prefer existing Avenize patterns, helpers and dependencies. Do not add a dependency for a small utility. Avoid speculative abstractions and feature creep.

## Avenize invariants

- Tenant isolation and database-enforced authorization are non-negotiable. Client-side checks are UX, never security.
- Fail closed for unknown capabilities and unauthorized access.
- Never weaken RLS, SECURITY DEFINER grants, webhook verification, approval checks, idempotency or auditability to make a test pass.
- Financial, payment, subscription, entitlement and payroll truth must come from canonical server-side records.
- Intelligence is evidence-backed, best-effort and non-blocking; never invent business facts.
- Preserve accessibility, reduced-motion behavior, localization and mobile usability.
- Vercel is the intended authoritative hosting/deployment target. Cloudflare may continue serving existing production traffic during the controlled transition. Do not disable Cloudflare, change DNS, promote Vercel or cut production over until the Vercel candidate is verified and the owner explicitly approves the cutover.
- Keep Vercel on Free/Hobby unless the owner explicitly approves a paid upgrade.

## Release evidence

Distinguish these states explicitly:

- **Changed:** source diff exists.
- **Locally verified:** named checks ran successfully on the exact SHA.
- **CI verified:** GitHub Actions jobs actually allocated runners and executed steps on that SHA.
- **Independently reviewed:** a reviewer other than the author examined the exact diff and evidence.
- **Staging verified:** the real journey passed in a disposable, scoped staging environment.
- **Production verified:** an authorized production check passed. Never infer this from local tests.

A job that fails before runner allocation or has zero executed steps is infrastructure-blocked, not a source-code failure and not a pass. Never label an unexecuted check as green.

## Authority boundaries

This skill does not grant permission to merge, deploy, write production data, apply production migrations, change billing, spend money, send live communications or execute live payment transactions. Use isolated candidate branches and draft PRs. Ask for explicit authorization before any protected action.

Do not claim completion when a dependency, runner, reviewer, credential, external approval or required environment is missing. Finish all work that does not depend on that blocker.

## Response format

Keep reports short and decision-useful:
- delivered change and exact SHA;
- tests actually run and results;
- remaining blocker and why it blocks;
- skipped checks and material risk.

Do not repeat generic progress narration.
