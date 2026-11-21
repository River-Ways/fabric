# Spec Kit Adoption for Avenize

Status: proposed developer-tooling adoption
Scope: development workflow only; not an application runtime dependency.

## Upstream

- Repository: https://github.com/github/spec-kit
- Documentation: https://github.github.com/spec-kit/
- License: MIT (verify the pinned upstream release and its license before installation)
- Installation guidance: https://github.github.com/spec-kit/installation.html
- Existing-project guidance: https://github.github.com/spec-kit/how-to/existing-projects.html

Spec Kit is a developer tool for AI coding agents. It is not a service that should be bundled into the Avenize production application.

## Why Avenize is adopting it

Use Spec Kit to turn release and product requirements into traceable specifications, implementation plans, task lists, and convergence evidence. It complements rather than replaces repository CI, security scanners, code review, database replay, browser tests, or release approval.

Priority applications:

1. Redesign: document user journeys, responsive behaviour, visual constraints, accessibility, and browser acceptance criteria.
2. Release integration: specify the intended branch/commit ancestry and exact acceptance criteria before reconciling candidate work.
3. Security remediation: define each finding, affected trust boundary, threat scenario, fix, regression test, and independent verification.
4. Database reliability: specify migration preconditions, PostgreSQL 15/17 replay expectations, RLS and tenant-isolation tests, and rollback constraints.
5. Core modules: define end-to-end acceptance criteria for CRM, Projects, Finance, HR, Inventory, onboarding, and payments.

## Standard workflow

For a feature or bounded remediation:

1. Specify: record the user/business outcome, scope, non-goals, constraints, and measurable acceptance criteria.
2. Plan: inspect the existing architecture and contracts; choose the smallest compatible implementation.
3. Tasks: create independently verifiable tasks with dependencies and explicit test commands.
4. Implement: make changes on an isolated candidate branch; keep each change small and reviewable.
5. Analyze: check consistency between specification, plan, tasks, implementation, and tests.
6. Converge: rerun checks, record remaining gaps, and repeat implementation until the defined scope is satisfied.

Spec Kit's bug-fixing process may be evaluated as an opt-in extension for existing defects. Review extension source and permissions before installing it; community catalog entries are not security endorsements.

## Avenize guardrails

- Do not initialize over the populated repository blindly. Follow the upstream existing-project adoption guide; inspect generated files and use a clean isolated branch.
- Pin a reviewed Spec Kit release. Do not install an unpinned moving main branch in repeatable CI.
- Keep Specify CLI and agent assets in developer tooling, not in the shipped Vite bundle or production Worker.
- Never copy production secrets, customer records, payroll, payment data, or live database dumps into prompts or generated artifacts.
- Specifications and agent instructions do not grant authorization to deploy, merge, push, run production migrations, change billing, or execute live payments.
- Preserve tenant isolation, RLS, authentication, audit logging, and existing API/database contracts.
- Treat generated code and plans as untrusted until reviewed and tested.
- Record the exact base SHA, candidate SHA, tree SHA, commands, exit codes, and artifact links for release evidence.
- An implementation author must not serve as the sole independent reviewer of that implementation.
- A Spec Kit convergence result is not an Ads Gate approval. Ads Gate requires the repository's actual CI, security, database, browser, independent-review, and payment-verification evidence.

## Installation and adoption checklist

- [ ] Confirm the active coding agent integration supported by the pinned Spec Kit release.
- [ ] Review the upstream release, license, dependencies, install scripts, and permissions.
- [ ] Follow the upstream existing-project guide; do not overwrite existing agent instructions.
- [ ] Initialize only on an isolated candidate branch and inspect every generated/changed file.
- [ ] Create an Avenize constitution covering security, tenant isolation, data handling, accessibility, testing, maintainability, and release controls.
- [ ] Pilot the workflow on one bounded, non-production remediation.
- [ ] Compare task throughput and verification quality with the current workflow.
- [ ] Adopt more broadly only if it reduces rework without weakening evidence or controls.

## First pilot

Use a bounded redesign or non-production bug-fix slice. Produce:
- a specification with observable acceptance criteria;
- an architecture/implementation plan;
- a dependency-ordered task list;
- a tested candidate change;
- a convergence report listing passed checks and unresolved items.

Do not use the pilot to combine unrelated migrations or to authorize a production release.
