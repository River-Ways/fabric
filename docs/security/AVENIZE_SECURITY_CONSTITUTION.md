# AVENIZE SECURITY CONSTITUTION

**Version:** 1.0 — 2026-09-14  
**Status:** Mandatory engineering gate  
**Scope:** Web application, Supabase, Edge Functions, GitHub CI/CD, Vercel, browser storage, AI/Sarah, payments and operational tooling.

## 1. Security boundary

Security must be enforced server-side. UI visibility, route guards, TypeScript types and client-side checks are UX controls only.

The authoritative chain is:

`Identity → Membership → Object authorization → Tenant isolation → Business rules → Audit`

A request is denied by default when the caller, tenant, object, role or operation cannot be positively established.

## 2. Identity and MFA

- MFA is required for privileged identities and high-risk operations.
- Existing TOTP/backup-code MFA and passkey mechanisms must remain enforced before protected application access.
- MFA enrollment, disablement, recovery and backup-code regeneration are security-sensitive events.
- Backup codes are stored only as hashes and are single-use.
- Password reset, email change, MFA recovery and account-linking operations require appropriate re-authentication.
- Authentication endpoints remain server-side rate limited.

## 3. IDOR / BOLA

Every object read, create, update, delete, export, download and administrative action must verify authorization for the specific object.

Never trust client-supplied:

- `business_id`
- `organization_id`
- `owner_id`
- `user_id`
- object IDs
- role/member kind
- subscription/entitlement state

RLS and guarded SECURITY DEFINER functions are the authorization boundary. UUIDs are not authorization.

## 4. Mass assignment / property authorization

Mutations use explicit allowlists. Client JSON must never be spread directly into privileged database records.

The following classes are server-controlled unless a dedicated guarded operation explicitly permits them:

`role`, `member_kind`, `is_admin`, `business_id`, `organization_id`, `owner_id`, `subscription_status`, `payment_status`, `entitlement`, `created_at`, `updated_at`, audit fields, security fields and internal state.

Unexpected writable properties should be rejected or ignored safely and logged as a security event where appropriate.

## 5. PII and sensitive data

Avenize minimizes collection, transmission, storage and logging of personal and business-sensitive information.

Never place secrets, authentication material, payment credentials or sensitive business records in:

- URLs/query strings
- browser localStorage
- browser sessionStorage
- IndexedDB
- uncontrolled browser caches
- analytics payloads
- client error messages
- source code
- Git history
- CI logs

Transient onboarding state must be minimized and expire. Authentication tokens must remain under the authentication subsystem's controlled storage strategy.

## 6. Browser storage

Browser persistence is permitted only for low-risk UX state or public attribution metadata.

Approved examples include non-sensitive UI preferences, recent navigation state and public campaign attribution.

Sensitive values must be held in memory or in a server-controlled mechanism. Logout must clear application-owned ephemeral state. Supabase's own authentication persistence is exempt only where required by the authentication SDK and must not be duplicated into application storage.

A CI storage audit is mandatory and must fail on obvious secret/token/password/PII persistence patterns.

## 7. Rate limits and resource consumption

Rate limits are server-side and endpoint-specific. At minimum, protect authentication, MFA, password recovery, invitations, search, AI/Sarah, uploads, exports, bulk actions, payments and webhooks.

Every resource-intensive endpoint must have bounded:

- request body size
- array/batch size
- upload size
- query/page size
- execution time
- retry count

Rate-limit state must not depend on localStorage or another client-controlled value.

## 8. Timeouts and failure behavior

No request, webhook, browser operation or background task may wait indefinitely.

Timeouts must be explicit, bounded and appropriate to the operation. Retries use bounded exponential backoff and must be idempotent where an operation can mutate state.

Timeouts must fail closed for authorization/security decisions and fail safely for non-critical intelligence features.

## 9. CI/CD and supply-chain security

The release chain is security-sensitive production infrastructure.

- `main` is protected and production deployment is gated by certified CI.
- Workflows use least-privilege `permissions`.
- Secrets are never exposed to untrusted fork pull requests.
- Never use `pull_request_target` to execute untrusted repository code with production secrets.
- Production credentials are unavailable to ordinary test jobs.
- Dependencies are installed with the lockfile (`npm ci`).
- Dependency vulnerabilities are checked in CI.
- Code scanning and secret-pattern checks run before production.
- A production deployment must be traceable to an exact approved commit SHA.
- Post-deploy verification and rollback remain mandatory.
- Build artifacts must not be promoted from an untrusted source.

## 10. XSS / injection / browser execution

Treat all user content, uploaded metadata, CRM fields, AI output and external content as untrusted.

Do not inject untrusted HTML. Use React escaping and explicit sanitization where rich text is genuinely required. SQL, command, template and structured-data inputs must be parameterized/validated.

Security headers and CSP must be maintained as a defense-in-depth layer.

## 11. File and storage security

Private buckets remain private. Access is granted through membership-verifying, short-lived signed URLs.

Uploads require server-side MIME/type, size, path and authorization checks. File names and paths are treated as untrusted input. Executable content and path traversal must be rejected.

## 12. Payments and webhooks

Payment state is never trusted from the browser.

Provider webhooks require signature verification, replay/idempotency protection and provider-side verification before settlement. Plan, amount, currency and entitlement are resolved server-side.

## 13. AI / Sarah

AI input is untrusted. Prompt injection must not override system security policy.

Sarah may access only data authorized for the current user and tenant. Tool calls require server-side authorization. Generated output is data, not trusted instructions or executable code.

AI failures must not weaken authorization or business controls.

## 14. Audit and monitoring

Security-sensitive events include authentication failures, MFA changes, denied object access, privilege changes, mass-assignment attempts, rate-limit blocks, payment anomalies, webhook failures and administrative access.

Logs must exclude passwords, tokens, payment secrets and unnecessary PII.

Operational monitoring must distinguish application errors from security events and support investigation without granting broad data access.

## 15. Recovery and incident response

Backups must be access-controlled and restoration must be tested. Security incidents require containment, credential rotation, affected-session revocation, evidence preservation and documented recovery.

Data deletion/export operations must themselves be authorized and audited.

## 16. Mandatory security verification

Before the production gate can be marked closed, automated or controlled verification must demonstrate:

1. Cross-tenant object access is denied.
2. Privileged fields cannot be mass-assigned.
3. MFA cannot be bypassed for protected access.
4. Authentication and abuse endpoints rate-limit correctly.
5. Sensitive browser storage is absent.
6. CI cannot expose production secrets to untrusted PR code.
7. Dependency/security checks pass.
8. Payment/webhook replay and tampering are rejected.
9. Security headers and CSP are present.
10. Production deployment is traceable to the certified SHA.

**A green frontend test suite alone is never sufficient evidence of security.**
