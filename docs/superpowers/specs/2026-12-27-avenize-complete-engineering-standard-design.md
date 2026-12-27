# ACES-001 Design — Avenize Complete Engineering Standard

## Intent

Create one enforceable engineering operating standard for Avenize that integrates systems, requirements, reliability, verification/validation, release, operations, security, performance, configuration/change, risk and evidence engineering.

## Goals

- Preserve AMDCB-001 as the business destination and requirement authority.
- Preserve ACE-001 as evidence-driven orchestration.
- Preserve Mouse → Maize → Cheese as the execution cycle.
- Reuse existing CI and domain controls rather than duplicate them.
- Make task requirements, risk, evidence, lifecycle and approvals explicit.
- Add a small CI policy-integrity gate.

## Non-goals

- Rewriting existing CI/security/database/deployment workflows.
- Claiming one policy script can prove product or production readiness.
- Production deployment, DNS, database migration, payment or customer-data actions.
- Adding paid services or dependencies.

## Approaches considered

1. Documentation only — fast but unenforced and easy to ignore.
2. Replace/rebuild existing engineering pipelines — high risk, duplicative and likely to disturb established gates.
3. Integrate one standard, machine-readable contract, work-item template and narrow CI validator — selected because it adds enforceable governance while preserving domain-specific controls.

## Architecture

AMDCB-001 defines outcomes. ACES-001 defines discipline and controls. ACE-001 coordinates priorities, dependencies and evidence. Mouse → Maize → Cheese executes individual work. Existing domain CI gates prove the technical claims they own. A narrow validator checks only the integrity of the ACES contract and must not be represented as product certification.

## Constraints

- Work on the existing isolated PR #1140 branch.
- No production side effects.
- No new dependencies.
- Exact-SHA evidence only for CI/Preview assertions.
- Keep the Vercel Free/Hobby and production cutover approval boundaries.
