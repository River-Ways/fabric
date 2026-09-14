# Avenize ASVS-Aligned Verification Matrix

This is the repository evidence map for the Avenize subset of OWASP ASVS-style controls. It is not a substitute for an independent penetration test.

| Area | Avenize control | Evidence | State |
|---|---|---|---|
| V1 Architecture | Browser is untrusted; authorization is server/database enforced | `docs/AVENIZE_SECURITY_CONSTITUTION.md` | ENFORCED |
| V2 Authentication | Supabase Auth + existing launch security audit | `scripts/security_launch_audit.py` | ENFORCED |
| V3 Session | MFA/session controls and storage self-heal | `src/lib/AuthContext.tsx`, `src/lib/mfa.ts` | VERIFY-LIVE |
| V4 Access Control | Tenant membership, role, resource scope, RLS and explicit action contracts | `supabase/functions/_shared/ai-security.ts`, `sarah-execution.ts`, Supabase RLS, `security_surface_audit.py` | ENFORCED/PARTIAL |
| V5 Validation | Request normalization, bounded identifiers and explicit mutation contracts | AI security helper + launch audit + `security_surface_audit.py` | ENFORCED/PARTIAL |
| V6 Stored/Output Injection | Prompt-override rejection and explicit AI context allowlist | `supabase/functions/_shared/ai-security.ts`, `ask-avenize` | ENFORCED |
| V7 Cryptography | Provider-managed HTTPS/TLS and credential handling | Vercel/Supabase deployment configuration | VERIFY-LIVE |
| V8 Data Protection | Secret exclusion, minimized AI context, private storage and sensitive browser-storage gate | security audits + Storage contract + `security_surface_audit.py` | ENFORCED/PARTIAL |
| V9 Communications | Canonical CORS, security headers and wildcard-CORS CI gate | `_shared/cors.ts`, `vercel.json`, `security_cors_audit.py` | ENFORCED/PARTIAL |
| V10 Malicious Code | Dependency audit, Dependabot, CodeQL capability gate and release provenance | `.github/dependabot.yml`, security workflow, `release-provenance.yml` | ENFORCED/PARTIAL |
| V11 Business Logic | Payment/subscription amount and entitlement remain server-side | `paystack-initialize`, payment contract + production verification | VERIFY-LIVE |
| V12 Files | Private storage and signed access | production storage contract | VERIFY-LIVE |
| V13 API | Authentication, validation, CORS, rate limits and mass-assignment gate | launch audit + AI security helper + surface audit | ENFORCED/PARTIAL |
| V14 Configuration | Least-privilege CI permissions and secret isolation | `.github/workflows/*`, workflow audit | ENFORCED |
| V15 Logging | Platform activity/audit events including AI completion and security events | `emit_platform_activity` integration | ENFORCED/PARTIAL |

## Release interpretation

Repository controls marked ENFORCED still require deployment evidence where the matrix explicitly says VERIFY-LIVE. This matrix does not authorize a public high-assurance claim without live verification and independent security testing.
