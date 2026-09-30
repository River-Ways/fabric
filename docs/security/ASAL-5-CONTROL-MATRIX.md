# ASAL-5 Control Matrix

| Family | ASVS focus | Avenize evidence | Gate |
|---|---|---|---|
| Architecture | V1, V15 | threat model, trust boundaries, security architecture | review + CI |
| Validation | V1, V2 | typed boundaries, DB constraints, injection/static checks | CI |
| Frontend | V3 | CSP, HSTS, browser isolation, no executable inline scripts | CI + live |
| API | V4 | Edge auth matrix, validation, rate limits | CI + adversarial |
| Files | V5 | private buckets, signed URLs, MIME/size controls | DB + tests |
| Authentication | V6, V10 | Supabase Auth, MFA, WebAuthn/passkeys | E2E |
| Sessions | V7 | refresh/session hygiene and sensitive-action reauth | E2E |
| Authorization | V8 | RLS, tenant guards, RPC authorization | DB + adversarial |
| Tokens | V9 | server verification, no client private keys | static + runtime |
| Cryptography | V11 | TLS, WebAuthn, hashed recovery codes | review |
| Communication | V12 | HTTPS/HSTS and TLS-only external calls | live |
| Configuration | V13 | hardened headers and no debug leakage | CI + live |
| Data protection | V14 | private storage, minimum fields, retention | DB + review |
| Secure architecture | V15 | dependency integrity, safe boundaries, concurrency | CI |
| Logging/errors | V16 | security audit log and error boundaries | DB + review |
| WebRTC | V17 | meeting authorization and media access controls | adversarial |
| Payments | ASAL-5 extension | server pricing, signed webhooks, idempotency, ledger | E2E |
| AI/Sarah | ASAL-5 extension | tool authorization and untrusted-content boundary | red team |
| Tenant isolation | ASAL-5 extension | cross-business and membership-revocation tests | adversarial |
| Recovery | ASAL-5 extension | backup/PITR, restore and rollback runbooks | restore test |
| Supply chain | ASAL-5 extension | lockfile, audit, secret scanning and protected CI | CI/settings |
