# Avenize Security Control Matrix

Target: **A3 — AI-resistant, high-assurance SaaS**.

Status vocabulary: `ENFORCED` = code/CI control exists; `VERIFY-LIVE` = code exists but production configuration/runtime evidence is still required; `OPEN` = implementation required.

| Domain | Control | Status | Evidence / next action |
|---|---|---|---|
| Architecture | Security constitution | ENFORCED | `docs/AVENIZE_SECURITY_CONSTITUTION.md` |
| AI | Deny-by-default AI policy | ENFORCED | `supabase/contract/ai_security_policy.json` |
| AI | Deterministic AI policy audit | ENFORCED | `scripts/security_ai_audit.py` + CI |
| AI | Tool firewall at runtime | OPEN | Must wrap every privileged Sarah tool with identity/tenant/role/resource/risk checks |
| AI | Prompt injection isolation | OPEN | Treat user/docs/web/email/transcript content as data, not instructions |
| AI | Sensitive-context minimization | OPEN | Define and test field-level context allowlists |
| AI | High-risk human approval | OPEN | Enforce server-side for payment/permission/delete/security actions |
| Identity | Privileged MFA | VERIFY-LIVE | Confirm production enforcement for admin/security roles |
| Authorization | Tenant isolation | ENFORCED | Supabase RLS + server-side authorization; live regression suite required |
| Authorization | Mass-assignment resistance | OPEN | Audit mutation payload allowlists and privileged fields |
| API | Authentication | ENFORCED | Existing launch audit + Supabase Auth |
| API | Input validation | ENFORCED | Existing launch audit; expand abuse tests |
| API | Rate limiting | ENFORCED/PARTIAL | Existing auth/AI limits; complete endpoint/tenant/user velocity matrix |
| API | Bot protection | OPEN | Configure challenge/risk control on signup/auth/abuse-sensitive routes |
| Browser | Security headers | ENFORCED | Vercel headers + CSP Report-Only baseline |
| Browser | CSP enforcement | VERIFY-LIVE | Observe report-only violations, then move to enforced CSP after allowlist is complete |
| Secrets | Client secret exclusion | ENFORCED | Existing launch audit + new AI audit |
| Secrets | Historical secret purge/rotation | VERIFY-LIVE | Repository history and provider credentials require explicit verification |
| Supply chain | Dependency audit | ENFORCED | `npm audit` in CI |
| Supply chain | CodeQL | ENFORCED | Security-extended CodeQL workflow |
| Supply chain | PR dependency review | ENFORCED | GitHub dependency-review workflow |
| CI/CD | Least-privilege workflow permissions | ENFORCED | Security workflow explicitly scopes permissions |
| CI/CD | Production approval boundary | VERIFY-LIVE | Verify repository/Vercel production environment protection |
| CI/CD | Immutable/provenance release | OPEN | Add artifact provenance/signing and deployment evidence |
| Data | Private storage | ENFORCED | Existing production audit; signed access pattern |
| Data | Bulk export controls | OPEN | Rate limit + approval + audit high-volume export operations |
| Monitoring | Security event telemetry | ENFORCED/PARTIAL | Existing platform activity/audit infrastructure; add AI tool security events |
| Monitoring | Automated anomaly detection | OPEN | Define account/tenant/IP/route velocity baselines and alerts |
| Recovery | Backup isolation | VERIFY-LIVE | Verify backup credentials cannot mutate production and restore test exists |
| Recovery | Incident containment | OPEN | Document independent credential revocation and emergency lockdown path |
| Verification | ASVS-aligned verification | OPEN | Build Avenize subset from OWASP ASVS 5.0 and map each requirement to evidence |
| Verification | External penetration test | OPEN | Required before claiming high-assurance security externally |

## Release rule

No row marked `OPEN` may be described as complete. `VERIFY-LIVE` requires evidence from the actual deployed environment, not repository inference.
