# Avenize Security Assurance Level 5 (ASAL-5)

ASAL-5 is Avenize's internal security-assurance profile. It is not an OWASP-defined level or certification.

## Baseline
- OWASP ASVS 5.0.0 Level 3 for applicable application requirements.
- NIST digital identity guidance.
- CISA Secure-by-Design and defense-in-depth.
- Supabase production security guidance.
- Cloudflare production-edge controls.
- GitHub supply-chain and CI security controls.

## Closure rule
A control is closed only when it is implemented, enforced at the correct trust boundary, automatically tested where practical, production-verified where applicable, and recoverable/auditable when failure occurs.

## Seven waves
1. Foundation — threat model, architecture, identity, authorization, database.
2. Secrets & application — secrets, APIs, browser security.
3. Data & AI — storage, uploads, Sarah, prompt/tool security.
4. Business-critical — payments, business logic, meetings.
5. Infrastructure — Cloudflare, Vercel, Supabase, supply chain, CI/CD.
6. Resilience — monitoring, backups, disaster recovery, incident response.
7. Proof — adversarial testing, production verification, final gate.

Client permissions are UX only. Authorization is enforced by RLS, server/Edge authorization and provider verification. Sarah is never an authorization mechanism. Payment UI is never the payment source of truth.

## Evidence required
Repository security gate, dependency/secret scan, database advisor result, SECURITY DEFINER review, RLS/tenant adversarial tests, production header probe, auth/session tests, storage tests, AI red-team tests, payment/webhook tests, restore evidence, incident exercise and external penetration testing for final high-assurance sign-off.

No product is unhackable. ASAL-5 means layered preventive, detective, containment and recovery controls with maintained evidence.
