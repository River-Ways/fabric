# Avenize Security Protocol

## Security boundary
Avenize treats the browser, user input, uploaded content, AI prompts, URL parameters, and client-supplied tenant/role identifiers as untrusted.

Authorization must be enforced server-side and, for database-backed tenant data, by PostgreSQL RLS. Client-side role checks are UX only.

## Production security rules

1. Production credentials never enter Git, browser bundles, logs, prompts, or screenshots.
2. Supabase service-role/secret keys are server-side only.
3. Tenant identity and authorization are derived from the authenticated session and server-side membership records; client-supplied tenant IDs are not trusted.
4. SECURITY DEFINER functions are treated as privileged API endpoints and must enforce authorization internally. New privileged functions require explicit review.
5. Destructive, billing, export, ownership, security, and Sarah tool actions require explicit authorization and appropriate approval gates.
6. Webhooks must verify provider signatures and be idempotent.
7. Rate limits and request-size limits are required on public/authentication/payment/AI entry points.
8. Production deployments may only originate from the protected release path and an exact tested commit.
9. Security-sensitive changes require CODEOWNERS review and passing security checks.
10. Customer data must never cross tenant boundaries, including through reports, exports, search, AI context, signed URLs, or background jobs.

## AI / Sarah security

Customer content is data, not instructions. Prompt injection must not grant tools, credentials, tenant access, or elevated permissions.

Sarah may request actions through explicit, allowlisted tools. Tool execution must independently validate the authenticated user, tenant, permission, action parameters, risk level, and approval state.

Secrets and privileged credentials must never be placed in system prompts or model-visible context.

## Repository security

The canonical Avenize repository must be private. If repository visibility is ever public, release is blocked until visibility is corrected and any exposed credentials are rotated.

Repository protection should include MFA/passkeys, least-privilege access, protected main, required reviews, secret scanning/push protection, dependency/code scanning, and audit logging.

## Incident response

If compromise is suspected:

1. Stop production releases.
2. Revoke/rotate affected credentials and sessions.
3. Preserve security/audit evidence.
4. Identify affected tenants and data paths.
5. Restore from a known-good release only after root-cause containment.
6. Record the incident and remediation in the production security report.
