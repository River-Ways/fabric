# Superpowers for Avenize — Engineering Adoption

Status: repository workflow adopted; coding-agent plugin activation is harness-specific and must be verified in the active OpenDev AI environment.

Upstream: https://github.com/obra/superpowers
Upstream license: MIT (see upstream LICENSE)
Repository: River-Ways/fabric

## Authority and precedence

Where instructions conflict, the higher entry wins. This order is binding.

1. **User instructions and explicit approvals.**
2. **Existing Avenize security, architecture, release and production governance** — `AGENTS.md`, `CLAUDE.md`, the contract registry, domain constitutions, security rules and release gates.
3. **The Avenize closeout sequence:** FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE.
4. **Relevant Superpowers methods and skills.**
5. **Existing specialist-role and agent-handoff guidance.**

Rules that follow from this order:

- Superpowers must not reopen decisions that are already approved.
- Brainstorming must not block or interrupt an explicitly authorised bounded fix.
- Specialist assignment must not create duplicate or conflicting workstreams.
- Existing Avenize acceptance criteria and evidence requirements remain authoritative.
- No skill may authorise a push, merge, production deployment, migration, secret change or payment action. Those require explicit approval.

## Purpose

Use Superpowers as the coding agent's development methodology, not as an Avenize runtime dependency. It must improve the reliability of code changes without adding application bundle weight, production services, secrets, or a second engineering governance system.

Avenize's existing architecture and contracts remain authoritative. This document supplements, and does not replace, `AGENTS.md`, `CLAUDE.md`, the contract registry, domain constitutions, security rules, and release gates.

## Required workflow

For every non-trivial code change, follow the relevant upstream skills in this order:

1. **Understand / brainstorm** — establish the user outcome, constraints, affected journeys, and acceptance criteria. Do not ask redundant questions when the repository and approved decisions already answer them.
2. **Investigate systematically** — reproduce the defect, trace the call graph/data flow, identify the root cause, and record evidence before changing code.
3. **Plan** — produce small, ordered tasks with exact files, dependencies, risks, and executable verification commands.
4. **Isolate** — use a dedicated branch/worktree for independent work; establish a clean baseline and avoid concurrent edits to the same paths.
5. **Test-driven implementation** — for bug fixes and behavior changes, write a regression test, observe it fail for the intended reason, implement the smallest fix, then observe it pass. Do not manufacture a failing test unrelated to the defect.
6. **Review** — review the diff against the plan and Avenize contracts. A reviewer distinct from the implementer should inspect high-risk or cross-domain changes where subagents are available.
7. **Verify before completion** — run the narrow test first, then all applicable repository gates. Capture command, exit status, and meaningful output. Distinguish code/local/CI/live/real-journey evidence.
8. **Close the branch safely** — report changed paths, commits, tests, unresolved risks, and whether the work is unmerged, merged, or deployed. Never merge or deploy without the approvals already required by Avenize governance.

## Avenize-specific execution contract

Use the established closeout sequence:

**FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE**

Prioritize existing blockers and approved closeout work; do not create a parallel roadmap or add product features merely because a Superpowers skill suggests brainstorming.

### Non-negotiable safeguards

- Preserve the current architecture and canonical sources of truth.
- Follow database RLS, tenant isolation, server-side authorization, payment state-machine, entitlement, and contract-manifest rules.
- Do not introduce duplicate tables, ledgers, events, state machines, feature gates, or infrastructure.
- Do not weaken security controls to make tests pass.
- Do not add fake/demo customer data or fabricate evidence.
- Do not put credentials, service-role keys, customer secrets, or private test data in source, docs, prompts, or logs.
- Do not change production configuration, apply production migrations, deploy, merge, or alter payment settings without the explicit approval required by existing instructions.
- A green build is not production proof. Report unavailable live checks as BLOCKED or UNVERIFIED.
- Keep changes scoped. Do not reformat or rewrite unrelated files.
- Avoid parallel agents editing the same files or migration sequence. Reconcile branch collisions before proceeding.

## Priority application areas

Apply this workflow to the current Avenize closeout register, with priority to:

1. Authentication and Supabase configuration / recovery.
2. Database migration ordering, schema consistency, and contract integrity.
3. Notifications and all application/database writers.
4. Workspace membership, roles, permissions, and tenant isolation.
5. Customer One onboarding and complete real-user journey.
6. Ads Gate evidence and production readiness.
7. Performance regressions and build/runtime size only where supported by measurements.

Do not infer that any item is currently broken or open from this list; consult the current issue register and latest evidence first.

## Harness installation and activation

Superpowers is a coding-agent plugin/skills package. A repository document cannot install or activate it inside a remote agent's private runtime. The operator must install it in each coding-agent harness that will use it, then verify that the `using-superpowers` bootstrap and relevant skills are actually available in a fresh session.

Use the upstream README as the source of truth for supported harnesses and current commands:
https://github.com/obra/superpowers#installation

For OpenCode, follow the upstream installation guide:
https://raw.githubusercontent.com/obra/superpowers/refs/heads/main/.opencode/INSTALL.md

For Claude Code, Codex, Cursor, Copilot CLI, Gemini CLI, and other supported harnesses, use the exact corresponding upstream instructions. Do not assume that an OpenCode, Claude Code, or Codex installation activates Superpowers in OpenDev AI. If OpenDev AI is not explicitly listed as a supported harness, report compatibility as unverified and ask its operator to expose/install the supported skills integration; do not claim successful activation.

Do not vendor a stale copy of upstream skills into the application or add Superpowers to `dependencies` / `devDependencies`. Keep upstream skill updates managed by the harness/plugin mechanism.

## Verification and reporting template

For each work item, report:

- **Outcome:** what user-visible or system behavior is being fixed.
- **Root cause:** evidence-backed explanation.
- **Plan:** files and smallest safe change.
- **Regression test:** test added/updated and proof it failed before the fix where applicable.
- **Verification:** exact commands, exit codes, and results.
- **Independent review:** reviewer and findings, or why unavailable.
- **Risk / blockers:** production credentials, external infrastructure, CI quota, or approvals still required.
- **Disposition:** OPEN / FIXED-LOCALLY / CI-VERIFIED / LIVE-VERIFIED / REAL-JOURNEY-VERIFIED / BLOCKED.
- **Commit / branch:** exact identifiers.
- **Next action:** one concrete step.

Never collapse these dispositions into a single ambiguous “done”.
