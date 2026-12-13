# Avenize Software Factory — Operating Contract

Status: Foundation implementation
Owner: Avenize engineering
Canonical repository: https://github.com/River-Ways/fabric
Canonical source branch: main

## Purpose

Coordinate continuous, evidence-led improvement of the Avenize codebase without creating a second product platform, duplicate task database, or uncontrolled production agent.

The factory is an engineering operating capability. Avenize remains the source of truth for application code, business data, authorization, governance, and production state.

## Existing components to reuse

- GitHub Issues: canonical engineering work queue and durable issue history.
- GitHub Pull Requests: isolated implementation, review, and evidence artifact.
- `.agents/AGENT_ENGINEERING_HARNESS.md`: agent capability, safety, and evidence contract.
- `docs/operations/AI_DEV_OPERATING_SYSTEM.md`: multi-tool work packet and continuous closure loop.
- `docs/SARAH_FABLE_ORCHESTRATION_CONSTITUTION.md`: bounded plans, dependencies, evidence, and approval boundaries.
- `paperclip/COMPANY.md` and `paperclip/agents/`: optional external agent-company configuration.
- `scripts/agent-harness-gate.mjs`: deterministic harness contract.
- `scripts/avenize_control_plane.py`: composed engineering and production checks.
- Existing CI, security, schema, UX, migration, and Cloudflare release gates.

Do not introduce another task queue, memory database, deployment platform, or agent framework until a demonstrated gap cannot be met by these components.

## Work lifecycle

1. DISCOVER — inspect the current repository, issues, pull requests, checks, and relevant architecture.
2. CLASSIFY — record severity, affected modules, dependencies, risk, and evidence status.
3. PLAN — define one bounded task with observable acceptance criteria and explicit non-goals.
4. IMPLEMENT — work on an isolated branch; keep changes small and reversible.
5. VERIFY — run relevant deterministic tests and record exact commands and results.
6. INDEPENDENTLY VALIDATE — a reviewer other than the implementer challenges the diff, tests, security, and acceptance evidence.
7. CERTIFY — classify each requirement as PASS, FAIL, BLOCKED, or NOT RUN; never infer a pass.
8. CLOSE — close the work item only when its definition of done is satisfied.
9. LEARN — record reusable lessons and regression controls in the repository's existing documentation and issue/PR history.
10. RE-SCAN — find the next unblocked, highest-value task.

## Existing role model

Retain the existing Avenize agent-company roles and reporting structure. Do not create parallel or duplicate agent roles merely to imitate another vendor's org chart. Assign a named accountable role to every work item; specialists may be activated only when the task requires them.

## Execution boundaries

### Allowed without production approval

- Read repository source, documentation, issues, pull requests, and public build/test evidence.
- Create bounded work plans and issue proposals.
- Create isolated branches and draft pull requests.
- Run local or isolated tests that do not access production data or perform external transactions.
- Prepare deployment and migration plans without executing them.

### Human approval required

- Merge or otherwise promote sensitive changes.
- Production deployments, routing changes, and rollback execution.
- Database migrations or production data writes.
- Secrets, credentials, billing, payments, refunds, and subscription changes.
- Permission, identity, tenant-boundary, or security-policy changes.
- External messages, customer-impacting browser actions, or irreversible operations.

A tool being available does not grant authority to use it.

## Verification and evidence

Every task must identify:
- exact repository and commit SHA;
- affected files, modules, and dependency edges;
- acceptance criteria and regression/negative controls;
- test commands, environment, and actual results;
- independent reviewer and findings;
- security and tenant-boundary impact;
- production verification status where applicable;
- unresolved blockers and the precise owner action.

Evidence labels:
- SOURCE-CONFIRMED
- TEST-CONFIRMED
- BROWSER-CONFIRMED
- SECURITY-CONFIRMED
- PRODUCTION-CONFIRMED
- INFERRED
- BLOCKED
- NOT RUN

A successful build is not proof of a successful user journey. A preview is not production. A queued or runner-allocation failure is not a test result.

## Runtime activation boundary

The repository contains an agent-company package and deterministic engineering controls. Importing the Paperclip package does not itself provision an agent runtime, model provider, credentials, persistent workers, or a running scheduler.

Runtime adapters must be configured separately by an authorized operator. Provider credentials and machine-specific configuration must never be committed. Until a runtime is configured and observed executing a bounded task, the autonomous worker pool is NOT ACTIVE.

## Initial milestone

The first milestone is a verified foundation:
- canonical repository references;
- one authoritative work queue;
- existing agent roles and guardrails reconciled;
- deterministic factory configuration gate;
- factory gate included in the existing CI/harness path;
- no new paid dependency, production migration, or deployment.

Subsequent milestones may add bounded task dispatch, durable execution, independent review orchestration, and scheduled discovery only after runtime, budget, permissions, and failure-recovery contracts are proven.
