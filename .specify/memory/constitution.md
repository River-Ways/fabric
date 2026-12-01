# Avenize Engineering Constitution

## Mission
Avenize is an existing, multi-tenant business operating system. Engineering work must strengthen the connected operating model without rebuilding working product surfaces or creating parallel sources of truth.

## Governing principles

### 1. Preserve and understand the brownfield system
- Inspect the existing implementation, tests, migrations, contracts, and operating documentation before proposing changes.
- Prefer the smallest safe change that satisfies an approved requirement.
- Do not replace existing architecture, APIs, data models, or dependencies merely to fit a generated plan.
- Treat `AGENTS.md`, `CLAUDE.md`, canonical contract registries, security/RLS invariants, approved migrations, and domain constitutions as required repository context.

### 2. Security and tenant isolation are absolute
- Enforce authorization and business membership server-side and in database policies; frontend checks are UX only.
- Preserve Supabase RLS and canonical business scoping. Never weaken a policy or introduce a tenant bypass to make a test pass.
- Keep privileged credentials and secrets out of source, logs, specifications, fixtures, and client bundles.
- Unknown permissions, entitlements, and capabilities fail closed.
- Security changes require negative tests as well as positive tests.

### 3. Operational truth only
- Never introduce fabricated, demo, mock, or fallback business data into production user journeys.
- Do not invent financial totals, customer activity, payment state, analytics, performance, or AI recommendations.
- Distinguish code completion, local verification, CI verification, live verification, and real-user-journey verification.
- A passing mock or local test is not proof of production readiness.

### 4. Preserve authoritative contracts
- Reuse canonical database entities, event flows, APIs, state machines, and registries.
- Do not create a second source of truth for payments, subscriptions, pricing, entitlements, financial state, or tenant identity.
- Database migrations must be additive and justified; production migrations require explicit authorization.
- Cloudflare Workers is the authoritative production serving/deployment path for this project. Do not activate Vercel deployment paths or change release infrastructure as part of unrelated work.

### 5. Test the behavior and its failure modes
- Every requirement must have observable acceptance criteria.
- Add or update tests at the correct layer: unit, integration, database/RLS, browser journey, security, and production verification as appropriate.
- Include negative controls for security and data-integrity tests; tests must isolate their own fixtures and residue.
- Run the narrowest relevant checks first, then required repository gates.
- Report commands, outcomes, environment, and limitations accurately. Never claim a test ran when it did not.

### 6. Independent verification
- The implementer cannot be the sole certifier of their own work.
- QA must inspect the resulting diff and independently execute acceptance checks.
- Security review is required for authorization, tenant isolation, secrets, CSP, consent, payment, and sensitive-data changes.
- Any failed or unavailable check remains visible as failed, blocked, or not run; do not convert it to a pass.

### 7. Controlled agent execution
- Agents work only within explicitly assigned task scope.
- Read-only inspection is the default. No production writes, production migrations, deployment, release, merge, billing/payment actions, or secret changes without explicit authorization.
- Agents must not bypass repository gates, suppress errors, weaken tests, or expand scope to claim progress.
- Record evidence and blockers in the feature task/evidence ledger.

### 8. User experience and accessibility
- Preserve responsive behavior, keyboard access, semantic markup, accessible contrast, and reduced-motion preferences.
- User appearance preferences and workspace branding remain distinct concerns.
- Prefer coherent shared patterns over module-specific visual forks.

### 9. Delivery discipline
- Prioritize launch-critical security, reliability, real-user journeys, and revenue-critical workflows ahead of cosmetic or experimental work.
- Keep specifications bounded and tasks small, ordered, and independently verifiable.
- A feature is complete only when its acceptance criteria and required verification evidence are satisfied; checked task boxes alone do not certify release readiness.

## Required feature artifacts
Each substantial feature must have:
- A problem statement and explicit scope/non-goals.
- User stories and measurable functional requirements.
- Acceptance scenarios, including failure and authorization cases.
- An implementation plan grounded in the current repository.
- Dependency-ordered tasks with verification commands/evidence.
- A final convergence report listing satisfied, unsatisfied, blocked, and unverified requirements.

## Change control
If a requirement conflicts with repository security, canonical contracts, production safeguards, or an existing approved constitution, stop and surface the conflict. Do not silently choose the easier implementation.
