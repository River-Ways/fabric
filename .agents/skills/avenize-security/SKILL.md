---
name: avenize-security
description: Review and fix Avenize security defects with tenant-aware threat modeling, least privilege, reproducible regression tests and safe staging validation.
---

# Avenize security

Use for RLS, authorization, SECURITY DEFINER functions, auth/session controls, secrets, dependency advisories, webhook/payment paths, PII/payroll, file uploads, rate limits and security release gates.

## Security workflow

1. Identify assets, trust boundaries, attacker capabilities, entry points and tenant scope.
2. Trace authorization from browser/API through edge functions and database policies/functions. Treat frontend gating as non-authoritative.
3. Reproduce with both positive and negative controls: authorized member, non-member, anonymous, service/internal caller where relevant, cross-tenant access and replay/retry.
4. Test the old vulnerable behavior or an equivalent negative control when safe. Ensure fixtures clean their own residue; stale rows must not make a broken test pass.
5. Fix the shared root cause. Prefer explicit grants, least privilege, server-side membership checks and narrowly scoped service-role behavior.
6. Add regression coverage for allowed and denied cases, including idempotency and concurrency where relevant.
7. Verify on disposable databases and synthetic tenants. Never point destructive or adversarial tests at production.

## SQL and migration safety

- Never rewrite migration history to hide a defect.
- Preserve replay safety and deterministic ordering.
- Test fresh application and replay on supported PostgreSQL versions using disposable databases.
- Verify effective grants and policies, not just migration text.
- Inspect late migrations and generated artifacts that may override earlier security fixes.
- Never use production credentials or a production database URL for local tests.

## Dependency security

- Confirm the advisory, affected dependency path, fixed version and lockfile resolution.
- Change the smallest dependency surface; keep lockfile and manifest consistent.
- Verify installed dependency tree, production dependency audit, relevant tests and build.
- A version string in package.json is not proof the fixed version is installed.
- Review transitive package changes and provenance.

## Penetration testing

- Only test explicitly authorized targets and written scope.
- Use a disposable, allowlisted staging environment with synthetic data.
- Deny production network routes and production secrets to the scanner.
- Record tool version, target allowlist, configuration, run logs and finding reproduction.
- Triage false positives, remediate validated findings and independently retest.
- Never execute destructive, persistence, credential theft or lateral-movement actions against real users or systems.

## Evidence and stop conditions

Record exact commit/tree SHA, database version, migration count, command, exit code, policy/grant results and sanitized logs. Separate source findings from runner/environment failures. Escalate only for scope, access, legal, production or spend approval; continue other safe work.
