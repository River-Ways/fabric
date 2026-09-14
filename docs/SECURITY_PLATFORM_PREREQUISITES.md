# Security Platform Prerequisites

These are repository/platform controls that cannot be proven from source code alone.

## GitHub

Before treating Avenize as A3-complete:

1. Enable the repository's **Dependency graph** so Dependency Review can run.
2. Enable **GitHub Code Security / Advanced Security** for the private repository if CodeQL is to be enforced.
3. Set repository variable `AVENIZE_CODEQL_ENABLED=true` only after Code Security is enabled and the CodeQL workflow has produced a successful run.
4. Set repository variable `AVENIZE_DEPENDENCY_REVIEW_ENABLED=true` only after Dependency Review has a successful baseline run.
5. Configure branch protection/rulesets so required security checks cannot be bypassed by direct pushes.
6. Require review for changes touching authentication, authorization, payments, Supabase migrations, edge functions, workflows, and security policy.
7. Keep the default `GITHUB_TOKEN` permission at read-only and grant write permissions only to workflows that demonstrably need them.

## Production

1. Verify Vercel production deployment protection and approval boundaries.
2. Verify Supabase production credentials are unavailable to normal developer shells and browser builds.
3. Verify privileged secrets are rotated after any suspected exposure.
4. Verify backup isolation and a successful restore test.
5. Verify production security telemetry and incident escalation.

## AI/Sarah

1. Runtime AI tools must call the shared AI security primitives before privileged execution.
2. Every tool must supply authenticated user, tenant, role/permission, resource scope, rate-limit and audit context.
3. High-risk and critical actions must enforce the human-approval policy server-side.
4. Context passed to an AI model must use an explicit field allowlist.

These prerequisites are intentionally separate from source-level claims because platform configuration is part of the actual security boundary.
