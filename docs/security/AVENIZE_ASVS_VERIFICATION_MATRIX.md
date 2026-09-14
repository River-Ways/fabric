# Avenize ASVS-Aligned Verification Matrix

This is the repository evidence map for the Avenize subset of OWASP ASVS-style controls. It is not a substitute for an independent penetration test.

| Area | Avenize control | Evidence | State |
|---|---|---|---|
| V1 Architecture | Browser is untrusted; authorization is server/database enforced | `docs/AVENIZE_SECURITY_CONSTITUTION.md` | ENFORCED |
| V2 Authentication | Supabase Auth + existing launch security audit | `scripts/security_launch_audit.py` | ENFORCED |
| V3 Session | MFA/session controls and storage self-heal | `src/lib/AuthContext.tsx`, `src/lib/mfa.ts` | VERIFY-LIVE |
| V4 Access Control | Tenant membership, role, resource scope, RLS | `supabase/functions/_shared/ai-security.ts`, Supabase RLS | ENFORCED/PARTIAL |
| V5 Validation | Request normalization and explicit mutation contracts | AI security helper + launch audit | ENFORCED/PARTIAL |
| V6 Stored/Output Injection | Prompt-override rejection and explicit AI context allowlist | `supabase/functions/_shared/ai-security.ts`, `ask-avenize` | ENFORCED |
| V7 Cryptography | Provider-managed HTTPS/TLS and credential handling | Vercel/Supabase deployment configuration | VERIFY-LIVE |
| V8 Data Protection | Secret exclusion, minimized AI context, private storage | security audits + Storage contract | ENFORCED/PARTIAL |
| V9 Communications | Canonical CORS and security headers | `_shared/cors.ts`, `vercel.json` | ENFORCED/PARTIAL |
| V10 Malicious Code | Dependency audit, Dependabot, CodeQL capability gate | `.github/dependabot.yml`, security workflow | ENFORCED |
| V11 Business Logic | Payment/subscription entitlement remains server-side | payment contract + production verification | VERIFY-LIVE |
| V12 Files | Private storage and signed access | production storage contract | VERIFY-LIVE |
| V13 API | Authentication, validation, CORS, rate limits | launch audit + AI security helper | ENFORCED/PARTIAL |
| V14 Configuration | Least-privilege CI permissions and secret isolation | `.github/workflows/*`, workflow audit | ENFORCED |
| V15 Logging | Platform activity/audit events including AI completion events | `emit_platform_activity` integration | ENFORCED/PARTIAL |

## Release interpretation

Repository controls marked ENFORCED still require deployment evidence where the matrix explicitly says VERIFY-LIVE. This matrix does not authorize a public high-assurance claim without live verification and independent security testing.
