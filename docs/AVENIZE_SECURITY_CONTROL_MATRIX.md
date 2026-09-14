# Avenize Security Control Matrix

Target: **A3 — AI-resistant, high-assurance SaaS**.

Status vocabulary: `ENFORCED` = code/CI control exists; `VERIFY-LIVE` = code exists but production configuration/runtime evidence is still required; `OPEN` = implementation required; `ENFORCED/PARTIAL` = the protected surface is enforced but coverage remains to be expanded.

| Domain | Control | Status | Evidence / next action |
|---|---|---|---|
| Architecture | Security constitution | ENFORCED | `docs/AVENIZE_SECURITY_CONSTITUTION.md` |
| AI | Deny-by-default AI policy | ENFORCED | `supabase/contract/ai_security_policy.json` |
| AI | Deterministic AI policy audit | ENFORCED | `scripts/security_ai_audit.py` + CI |
| AI | Tool firewall at runtime | ENFORCED/PARTIAL | Sarah execution enforces identity, tenant, role, target validation and durable requester rate limiting; extend the same contract to every future privileged AI tool |
| AI | Prompt injection isolation | ENFORCED | Native Sarah blocks instruction-override and sensitive-disclosure requests before reasoning |
| AI | Sensitive-context minimization | ENFORCED | Explicit AI context allowlist and minimized copilot snapshot; no arbitrary request/body fields are forwarded |
| AI | High-risk human approval | ENFORCED/PARTIAL | Sarah consequential actions use server-side approval records; extend approval boundary to payment/permission/delete/security operations |
| Identity | Privileged MFA | VERIFY-LIVE | Confirm production enforcement for admin/security roles |
| Authorization | Tenant isolation | ENFORCED | Supabase RLS + server-side authorization; live regression suite required |
| Authorization | Mass-assignment resistance | ENFORCED/PARTIAL | Sarah writes use explicit action payloads; deterministic CI audit rejects direct request-object database writes; continue auditing RPC contracts |
| API | Authentication | ENFORCED | Existing launch audit + Supabase Auth |
| API | Input validation | ENFORCED | Edge handlers validate bounded identifiers, strings, JSON and action fields; continue abuse tests |
| API | Rate limiting | ENFORCED/PARTIAL | Sarah chat and execution use business/user limits plus durable auth rate limiting; complete endpoint/IP velocity matrix and distributed limiting coverage |
| API | Bot protection | OPEN | Configure challenge/risk control on signup/auth/abuse-sensitive routes |
| API | CORS allowlist | ENFORCED/PARTIAL | Shared canonical-origin CORS is used by hardened browser-facing edge functions; CI fails wildcard CORS in tracked edge functions |
| Browser | Security headers | ENFORCED | Vercel headers + CSP Report-Only baseline |
| Browser | CSP enforcement | VERIFY-LIVE | Observe report-only violations, then move to enforced CSP after allowlist is complete |
| Browser | Sensitive browser storage | ENFORCED | Deterministic CI gate rejects token/secret/password/API-key material in localStorage/sessionStorage |
| Secrets | Client secret exclusion | ENFORCED | Launch audit + AI audit + browser secret gate |
| Secrets | Historical secret purge/rotation | VERIFY-LIVE | Repository history and provider credentials require explicit verification |
| Supply chain | Dependency audit | ENFORCED | `npm audit` in CI |
| Supply chain | CodeQL | ENFORCED | Security-extended CodeQL workflow, capability-gated |
| Supply chain | PR dependency review | ENFORCED | GitHub dependency-review workflow, capability-gated |
| CI/CD | Least-privilege workflow permissions | ENFORCED | Security workflow explicitly scopes permissions; CI is read-only |
| CI/CD | PR secret isolation | ENFORCED | GitHub deploy workflow no longer deploys from pull_request events with Vercel credentials |
| CI/CD | Production approval boundary | VERIFY-LIVE | Verify repository/Vercel production environment protection |
| CI/CD | Immutable/provenance release | ENFORCED/PARTIAL | `.github/workflows/release-provenance.yml` builds an immutable release archive and attests provenance; execution evidence is still blocked by current CI runner issue |
| Data | Private storage | ENFORCED | Existing production audit; signed access pattern |
| Data | Bulk export controls | ENFORCED/PARTIAL | `supabase/functions/data-export/index.ts` enforces membership/role/tenant scope, allowlisted entities, 5,000-record global cap, sensitive-role gates, expiry and download re-authorization; live deployment and abuse testing remain required |
| Data | Payment amount integrity | ENFORCED/PARTIAL | Paystack initialization now derives subscription amount, VAT, currency and plan from server-side pricing; verify live checkout/ledger/subscription journey |
| Monitoring | Security event telemetry | ENFORCED/PARTIAL | Existing platform activity/audit infrastructure; add AI execution/security events |
| Monitoring | Automated anomaly detection | ENFORCED/PARTIAL | `supabase/functions/security-anomaly-scan/index.ts` detects user/sensitive-action velocity and emits canonical audit alerts; configure Supabase Cron + Vault secrets and verify live job history |
| Recovery | Backup isolation | VERIFY-LIVE | Verify backup credentials cannot mutate production and restore test exists |
| Recovery | Incident containment | ENFORCED | `docs/security/AVENIZE_INCIDENT_CONTAINMENT_RUNBOOK.md`; live/provider-level credential revocation verification remains required |
| Verification | ASVS-aligned verification | ENFORCED/PARTIAL | `docs/security/AVENIZE_ASVS_VERIFICATION_MATRIX.md`; complete live evidence for VERIFY-LIVE rows |
| Verification | External penetration test | OPEN | Required before claiming high-assurance security externally |

## Release rule

No row marked `OPEN` may be described as complete. `VERIFY-LIVE` requires evidence from the actual deployed environment, not repository inference. `ENFORCED/PARTIAL` means the implemented boundary is real but coverage is not yet complete.
