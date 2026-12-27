---
name: avenize-delivery
description: Deliver Avenize engineering changes end-to-end with narrow scope, verified behavior, independent evidence and explicit release boundaries.
---

# Avenize delivery overlay

Use this with the upstream context, debugging and review skills. This project-specific overlay takes precedence over generic examples where Avenize's architecture or owner decisions differ.

## Required sequence

1. **Understand:** read root `AGENTS.md`, `CLAUDE.md`, relevant domain constitution, current branch, exact base SHA and working diff.
2. **Specify:** state the defect, root-cause hypothesis, affected paths, acceptance criteria and protected boundaries before editing.
3. **Reproduce:** establish a failing regression test or a concrete observable failure. Use negative controls when they make the test trustworthy.
4. **Implement:** fix the shared root cause with the smallest complete change. Preserve existing architecture and tenant boundaries.
5. **Verify:** run focused checks, then all required checks for the changed surface. Record exact commands, exit codes and exact commit SHA.
6. **Independently validate:** challenge the implementation and its evidence from a fresh perspective; inspect the diff, tests, failure paths and blast radius.
7. **Certify:** distinguish source changed, local checks passed, CI actually executed, independent review passed, staging verified and production verified.
8. **Close:** state delivered work, evidence, remaining blockers, next action and whether release is authorized.

## Non-negotiable constraints

- Never weaken RLS, authorization, webhook signatures, idempotency, approval checks or audit logging to make tests pass.
- Use disposable databases and synthetic tenants for destructive or adversarial tests.
- Never infer production readiness from a local build, preview URL, or a green job that did not execute steps.
- Avenize's intended production host is Vercel. Existing production traffic remains untouched until candidate verification and explicit cutover approval.
- No paid Vercel upgrade without explicit owner approval.
- No production release, DNS switch, production migration, customer-data mutation, live payment or secret disclosure without explicit authorization.
- Continue all safe, independent work when a protected action is blocked.

## Evidence record

For each completed task record:
- branch and exact commit SHA;
- files changed and root cause addressed;
- commands, exit codes and meaningful results;
- independent review findings and their disposition;
- CI run links and whether runners actually executed;
- staging/production evidence, or the precise reason it is unavailable;
- release state: **NO-GO** unless every required gate is proven.

Do not label a task complete when required verification is missing.
