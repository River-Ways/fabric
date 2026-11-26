# Avenize Agent Workforce

This directory defines the first version-controlled control plane contract for Avenize's agentic engineering workforce. It is deliberately provider-neutral: GitHub remains the source of truth, and no new hosted service is required to adopt the contract.

## Current state

- Control policy and task contract are versioned here.
- Execution provider: **not provisioned / not attested**.
- Autonomous dispatch: **disabled until a cloud executor passes the acceptance test**.
- No Replit dependency.
- No self-hosted runner or owner-device dependency.
- No production access is granted by these files.

Do not describe the workforce as active until an independent end-to-end run proves that a cloud worker can claim a task, work in an isolated workspace, publish a draft PR, survive interruption, and continue after ChatGPT and the owner's computer are offline.

## Initial architecture

1. **GitHub intake and source of truth** — issues, labels, branches, pull requests and evidence.
2. **Coordinator** — validates tasks against the policy, checks dependencies and assigns bounded work.
3. **Durable execution adapter** — a cloud-hosted worker with persistent checkpoints, idempotent dispatch, leases and bounded retries. OpenHands Cloud is the first adapter candidate; its V1 API and pilot prerequisites are documented in [`providers/openhands-cloud.md`](./providers/openhands-cloud.md). It remains unprovisioned until account access, current free-tier/model costs, repository permissions, data handling and unattended persistence are verified.
4. **Isolated coding workspaces** — one task per workspace/branch; no overlapping write ownership.
5. **Verification** — repository checks, security checks, preview build, staging browser QA and evidence capture.
6. **Independent review** — reviewer must not be the implementation agent; review is bound to the exact head SHA and tree.
7. **Approval gate** — pause before any action listed in `policy.json`; resume only after an auditable approval.

## Specialist roles

The coordinator may dispatch up to six specialists when actual execution capacity exists: product/business analysis; UX/design system; architecture/data/API; frontend/backend; AI/security/performance/infrastructure; independent QA/accessibility/release evidence. One integration lead owns dependency ordering and branch reconciliation. Role count is a concurrency ceiling, not a claim that seven agents are available.

## Task lifecycle

`queued -> claimed -> implementing -> verifying -> review_pending -> ready_for_approval -> completed`

A task may instead enter `blocked`, `failed`, or `cancelled`. Interrupted work returns to a resumable state only after lease expiry and checkpoint validation. Retries are bounded and must not repeat non-idempotent operations.

## First pilot acceptance test

- Trigger from a GitHub issue without a user prompt.
- Claim exactly one eligible task with a unique run ID and lease.
- Create an isolated branch/workspace from a recorded base SHA.
- Implement one low-risk repository-only change.
- Run actual repository tests and record commands plus raw outcomes.
- Open a draft PR with exact base/head SHA and tree.
- Obtain independent review tied to that head.
- Demonstrate pause at an approval gate and safe resume.
- Interrupt the worker and prove recovery without duplicate side effects.
- Prove execution continues while ChatGPT and the owner's computer are offline.
- Automatically select the next eligible task only after the prior task is safely terminal.

A scheduled ChatGPT automation or a successful preview build alone does not satisfy this acceptance test.

## Security and delivery rules

The machine-readable rules in `policy.json` are normative. The JSON Schema in `task-contract.schema.json` defines the minimum task/evidence envelope. Secrets and production/customer data must not be copied into model prompts, shared context stores, issue comments or build logs. Build and test untrusted repository code only inside an OS-enforced isolated sandbox with restricted network, scrubbed credentials, resource limits and disposable storage.

Production database writes/migrations, merges to main, production deployments, payment/billing actions, secret changes, permission changes, paid spend, runner allocation and irreversible/customer-impacting actions require explicit owner approval. No workflow may self-approve its own implementation or bypass a failed verification gate.
