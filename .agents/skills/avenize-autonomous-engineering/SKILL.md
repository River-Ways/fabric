---
name: avenize-autonomous-engineering
description: Apply Avenize repository-specific engineering, security, testing, and release boundaries to autonomous coding tasks. Use for every issue-to-PR implementation, bug fix, refactor, security change, database change, and release-readiness task in the Avenize fabric repository.
---

# Avenize Autonomous Engineering Rules

## Required first steps

1. Read the task issue, linked PRs, repository `AGENTS.md`, `.agents/AGENT_ENGINEERING_HARNESS.md`, and `agent-workforce/policy.json` when present in the checked-out revision.
2. Confirm the repository is exactly `akinsify00511-cpu/fabric`.
3. Record the base branch, exact base commit SHA and tree SHA before editing.
4. Check whether another open PR already owns the same issue or files. Do not duplicate or overlap work.
5. Convert the issue into observable acceptance criteria before editing.

## Source-of-truth precedence

- Follow the owner's latest explicit project directives and the active task's approval boundaries over historical notes in repository files.
- **Cloudflare is Avenize's authoritative hosting, DNS, Worker and deployment platform. Vercel is disabled and is not an approved deployment target.** Historical `AGENTS.md` or session notes that mention Vercel as an active provider are historical context, not permission to deploy or re-enable it.
- The canonical Worker name is `fabric`. Do not create, deploy, or repoint production resources as part of an ordinary repository task.
- If repository documentation conflicts with these current directives, record the conflict in the PR and propose a documentation correction. Do not change provider settings, credentials, DNS, billing or production infrastructure to resolve it.

## Safe execution scope

Allowed without additional owner approval:
- Read repository content and issue/PR discussions.
- Create an isolated feature branch with the configured prefix.
- Make focused repository changes within the issue scope.
- Run tests and security checks in the provider's isolated disposable workspace.
- Create or update a **draft PR** and attach honest evidence.
- Comment on the originating issue with progress and the draft PR URL.

Never do any of the following:
- Merge a PR or change the default branch.
- Deploy any Worker or application, including preview infrastructure, unless the task is explicitly approved for preview deployment.
- Run production database writes, migrations, seeders, or destructive SQL.
- Access production/customer data, payroll, bank data, payment credentials, or production secrets.
- Change billing, payment providers, subscription plans, Cloudflare plan, paid model settings, or any paid resource.
- Change repository permissions, GitHub App permissions, branch protection, security boundaries, or secrets.
- Modify GitHub Actions workflows or deployment configuration as part of an ordinary issue.
- Disable, weaken, bypass, or rewrite a failing test or security gate to make a task pass.
- Claim a test, build, review, preview or production verification passed unless it actually ran and its result is available.

If the issue requires any prohibited action, stop before that action, explain the exact blocker, and leave a draft PR or issue comment only if doing so is safe.

## Branch and change discipline

- Use one issue per branch and one task per workspace.
- Use the branch prefix configured for the OpenHands automation, e.g. `openhands/issue-<number>`.
- Do not push to `main`, `develop`, release branches, or another task's branch.
- Keep changes minimal and limited to the issue's acceptance criteria.
- Do not edit the same files owned by another active task.
- Never put secrets, tokens, credentials, customer data or raw sensitive logs in prompts, commits, PRs or issue comments.

## Validation and evidence

Run the narrowest relevant checks first, then broader checks when feasible. Use the repository's existing package scripts; do not invent replacement tests.

Every PR must state:
- Issue and objective.
- Exact base SHA, head SHA and head tree SHA.
- Changed paths.
- Commands actually run and raw outcomes.
- Checks not run, with the reason.
- Security and migration implications.
- Remaining risks and follow-up work.

A skipped check is not a pass. A local test result is not a GitHub Actions result. A preview build is not a production deployment certification.

## Review and completion

- Open PRs as drafts.
- Do not self-approve or claim independent review.
- The implementation agent cannot be the independent reviewer.
- Review must be against the exact PR head SHA and tree.
- A task is not complete merely because a PR exists.
- Continue only to the next eligible task after the current task has a recorded terminal state.
