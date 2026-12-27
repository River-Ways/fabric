# Plane — internal Avenize engineering workflow

**Classification:** INTEGRATE for internal work management; not part of the customer-facing Avenize product.
**Purpose:** Give River Ways/Avenize one accountable engineering backlog without creating a second source of truth for code or customer operations.

## System boundaries

| System | Authority |
|---|---|
| Plane | Work ownership, priority, due dates, dependencies, delivery state and team coordination |
| GitHub | Source code, branches, pull requests, reviews, CI results, commits and exact-SHA evidence |
| Avenize / Supabase | Customer business records, memberships, permissions, tasks and project data |
| Vercel | Preview and intended production deployment evidence, subject to the existing release approval boundary |

Plane is not a replacement for GitHub, the Avenize agent harness, the existing Paperclip/local-agent experiments, or the customer-facing Projects module. Do not mirror customer tasks or customer PII into the internal engineering workspace.

## Workspace setup

Create one internal workspace/project for **Avenize Engineering**. Keep the initial structure deliberately small:

- Platform and architecture
- Security, privacy and compliance
- Ads Gate and measurement
- Post-Ads product development
- Product experience and design
- Reliability, data integrity and release operations

Use labels for workstreams and risk, not a separate project for every PR. Start with the active work only; do not bulk-import the historical GitHub backlog.

## Delivery states

Configure equivalent Plane states in this order:

1. Backlog
2. Ready
3. In progress
4. Review
5. Verify
6. Integrate
7. Certify
8. Release ready
9. Released

Keep **Blocked** as a visible state with a named blocker, owner and next unblock action.

A state change is not proof by itself. The Avenize delivery contract remains:

**fix → verify → independently validate → certify → close**

- Review means a reviewer examined the exact diff.
- Verify means named checks actually ran on the exact candidate SHA.
- Integrate means required dependencies and connected workflows were tested together.
- Certify means the release criteria and evidence are complete.
- Release ready is not permission to deploy.
- Released requires the separately authorized release action and live evidence.

## Required issue fields and evidence

Every actionable issue should carry:

- Outcome and user/business impact.
- Acceptance criteria that can be observed.
- Priority and accountable owner.
- Risk classification and affected domain.
- Dependencies/blockers.
- Repository and branch/PR link.
- Exact candidate commit SHA.
- Tests/checks actually executed, including skipped or infrastructure-blocked checks.
- Independent reviewer and certification evidence where required.

One Plane issue should normally map to one GitHub issue or a coherent pull request. Link related PRs rather than copying diffs, logs or code into Plane. Update the Plane issue from the actual GitHub state; never invent a green status.

## Ads Gate and post-Ads continuity

Import/reconcile the active Ads Gate work from current GitHub PRs and evidence. Do not recreate already-closed historical tasks as new work. Preserve the distinctions between implementation, deployment, human session, transaction verification, independent review and final certification.

After Ads Gate, use the same workflow for product delivery, reliability, support, integrations, security and customer-value improvements. The backlog should be ordered by customer risk, business impact and dependency—not by which feature is most visually interesting.

## Adoption status and connector boundary

The operating workflow is documented, but no Plane workspace, account connection, API integration or self-hosted instance has been verified as operational. A Plane-specific ChatGPT connector did not surface in the current plugin-catalog search, so direct in-chat Plane issue creation and updates are not currently available through a connected Plane app.

Until the workspace is set up, GitHub PRs and repository workstream records remain the active source for engineering work. Do not describe Plane as adopted or operational before the acceptance criteria above are evidenced.

## Security and cost controls

- Internal workspace only; never invite customers into the engineering workspace.
- Do not store production secrets, access tokens, payment details or unnecessary customer-identifying information.
- Link to controlled evidence instead of pasting sensitive logs.
- Use the free/zero-cost option only if its current terms and limits meet the team's needs. Confirm current pricing before enabling billing.
- No paid hosting, paid plan, new server, DNS change or production integration is authorized by this document.
- If self-hosting is later evaluated, require a separate cost, backup, update, access-control and operational-readiness decision.

## Adoption acceptance

Plane is considered adopted only when:

- The internal workspace exists and access is restricted to authorized River Ways personnel.
- The active Ads Gate backlog is reconciled to GitHub without duplicate or stale work.
- Each active work item has an owner, acceptance criteria and source-of-truth link.
- At least one work item completes the full review → verify → integrate → certify lifecycle with exact-SHA evidence.
- The team can report active volume, blocked volume, overdue work and release readiness from current records.

Until those conditions are evidenced, Plane adoption is **planned**, not operational.
