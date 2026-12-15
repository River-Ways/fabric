# Avenize 13-Layer Production Security Assurance

**Status:** Assessment framework; not a completed audit, certification, or penetration test.  
**Applies to:** `avenize.com`, `app.avenize.com`, Cloudflare edge/Worker, Supabase, GitHub CI/CD, Paystack integration, storage, observability and connected providers.  
**Security baseline:** Avenize ASAL-5 internal profile; OWASP ASVS 5.0.0 Level 3 where applicable; NIST identity guidance; provider-specific hardening guidance.

## Purpose and closure rule

This scorecard establishes repeatable evidence for auditing the whole production stack. A passing repository test is not proof of production security. A configured control is not verified until its behavior is tested at the actual trust boundary. A blocked/challenged probe is **UNVERIFIED**, never PASS.

A control is CLOSED only when it is implemented, enforced at the correct trust boundary, tested automatically where practical, production-verified where applicable, and recoverable/auditable when failure occurs. No product is unhackable. Do not claim certification, encryption specifics, data residency, independent penetration testing, or audit completion without evidence.

## Scorecard scoring

Score each control:
- **0 — Missing/failed:** absent, broken, or exploitable.
- **1 — Implemented, unverified:** source/config exists but effective behavior is not proven.
- **2 — Tested:** automated/manual test passes in a controlled environment.
- **3 — Production verified:** safe production evidence confirms effective behavior.
- **N/A — Justified:** documented rationale and reviewer approval.
- **BLOCKED — Evidence unavailable:** probe blocked, credentials unavailable, provider limitation, or test cannot safely run. BLOCKED is not a pass.

Report per layer: status, score, evidence links, date, commit/deployment identifier, finding IDs, owner, remediation deadline and retest result. Do not turn N/A or BLOCKED into numeric passes. A simple percentage may be reported only as `earned points / applicable maximum points`, alongside counts of FAIL, BLOCKED and UNVERIFIED. Critical findings override the aggregate score.

## Thirteen production layers and required evidence

### 1. External perimeter and DNS
Inventory apex/app/assets domains, DNS records, certificate coverage, exposed services, subdomains, origin addresses and public endpoints. Check for dangling DNS, unexpected ports, unsafe redirects and accidental staging exposure. Evidence: dated DNS/TLS/endpoint inventory and approved scope.

### 2. Transport encryption
Verify HTTP-to-HTTPS behavior, TLS versions/ciphers as applicable, certificate chain/expiry, HSTS and secure service-to-service connections. Check that credentials, session tokens and sensitive payloads are not sent over plaintext. Evidence: live header/TLS results and provider configuration. Do not infer database transport encryption from the website's HTTPS lock.

### 3. Edge and network protection
Inspect Cloudflare DNS/proxy, Worker routing, WAF/security rules, rate limits, bot controls, origin bypass resistance and administrative access. Test the public edge without attempting destructive load. A managed challenge or unavailable origin is BLOCKED/UNVERIFIED, not a pass. Evidence: redacted rule export, test cases and live results.

### 4. Identity and authentication
Test signup, login, logout, password reset, MFA/TOTP, passkeys/WebAuthn, backup-code hashing and one-time use, session expiry/revocation, recovery abuse and rate limiting. Include user enumeration and privilege changes. Evidence: automated negative tests and production-safe verification.

### 5. Authorization and tenant isolation
Test every role and sensitive operation at the server/database boundary. Attempt cross-tenant reads/writes, IDOR/BOLA, role escalation, anonymous privileged RPC execution, storage-policy bypass and SECURITY DEFINER abuse. Review RLS policies, grants, pinned search_path and public views. Client-side visibility checks do not count as authorization. Use synthetic tenants and accounts only.

### 6. Application and API security
Scan/test injection, XSS, CSRF where relevant, unsafe redirects, CORS, request validation, SSRF where applicable, file/path handling, mass assignment, pagination/resource abuse and business-logic bypass. Exercise authorization on direct API requests, not only the UI. Evidence: reproducible test cases and regression tests.

### 7. Data storage, location and encryption at rest
Create a data-flow and data-location register covering Supabase database and backups, object storage, Cloudflare logs/analytics, GitHub artifacts, Sentry/telemetry, email providers, Paystack and any AI providers. For each, record data categories, region/location evidence, encryption-at-rest configuration, access principals, retention, subprocessors, transfer mechanism and deletion behavior. Distinguish provider hosting region from actual backup, log and processor locations. Verify settings and provider documentation/contracts; do not guess. Confirm database and object-storage encryption at rest from authoritative provider evidence. Test private buckets, signed URL expiry, access revocation, export, deletion and retention using synthetic records. Mark unknown location or encryption as UNVERIFIED and disclose it accurately.

### 8. Secrets and cryptographic controls
Run repository/history and build-artifact secret scans; rotate exposed credentials through an approved incident procedure. Inspect key storage, access scope, rotation, password hashing, random token generation, signing-key separation and cryptographic protocol choices. Never print secret values in reports or CI logs. Do not introduce paid tooling or change billing settings without explicit approval.

### 9. Payments and financial integrity
Test Paystack server-side transaction verification, webhook signature validation, replay resistance, idempotency, amount/currency/reference binding, duplicate and out-of-order events, abandoned/failed payments, refund/cancellation paths and entitlement consistency. The browser redirect or client-reported success is never the source of truth. Use test transactions and non-production credentials unless an explicitly approved production test is safe.

### 10. Files, integrations and AI
Test file type/content validation, size limits, private storage, signed URL controls, malware-handling expectations, OAuth scope minimization, integration secret handling, disconnect/deletion, provider retries and webhook authentication. Test prompt injection and tool/data access boundaries for AI features; AI output must not authorize privileged operations. Use synthetic data.

### 11. Dependencies and software supply chain
Run dependency vulnerability review, lockfile/integrity verification, secret scanning, CodeQL/static analysis and applicable license checks. Review GitHub Actions permissions, pinned actions, untrusted pull-request handling, artifact exposure, runner isolation and deployment credentials. Ensure a failed or skipped security job cannot silently become a green release. Preserve free-tier constraints and avoid new spend without approval.

### 12. Logging, monitoring and incident response
Verify security events are recorded without leaking passwords, tokens, payment data or unnecessary personal information. Confirm alerts reach a monitored owner and test escalation. Maintain incident severity definitions, containment, credential rotation, evidence preservation, provider contacts, customer/regulator notification decision paths and post-incident review. Run a tabletop exercise and record timings, decisions, gaps and follow-up owners.

### 13. Recovery, availability and governance
Inventory backups, retention, encryption, access restrictions, recovery point/time objectives, provider recovery limits and disaster-recovery dependencies. Perform a restore rehearsal in an isolated destination and validate integrity; a backup checkbox is not restore evidence. Review availability/rate-limit controls, change approvals, release gates, vulnerability disclosure handling, policy accuracy and independent penetration-test evidence.

## Audit-to-penetration-test pipeline

1. **Inventory and authorize:** identify production assets, owners, data flows, test windows and explicitly excluded systems. Get written authorization and rules of engagement before external testing.
2. **Static checks on every PR:** secret scanning, dependency review, CodeQL/static analysis, ASAL-5 gate, security contract tests, typecheck and unit tests.
3. **Build/release checks:** run the existing `npm run security:all`, `npm run avenize:security-audit`, build and relevant governance gates. Record exact commit and complete logs. These commands do not substitute for live production testing.
4. **Staging adversarial tests:** RLS/tenant isolation, authentication/recovery, storage, API authorization, payment/webhook, AI/tool boundary and negative tests with synthetic data.
5. **Production-safe verification:** TLS/headers, DNS/edge configuration, public route behavior, approved non-destructive probes, monitored alert test and provider configuration review. Respect Cloudflare challenges; never bypass controls without explicit authorization.
6. **Independent penetration test:** an external team tests the agreed scope with written permission, safe rate limits, emergency contact, data-handling terms and clear stop conditions. Cover unauthenticated and authenticated roles, tenant isolation, APIs, payment logic, storage and deployment perimeter. Require an executive summary, methodology/scope, findings with severity and reproducible evidence, limitations, remediation guidance and retest report.
7. **Triage and remediation:** create private tracked findings; classify severity using impact, exploitability and data/business impact; assign an owner and due date; add regression tests; avoid exposing exploit details publicly.
8. **Retest and close:** independent retest for critical/high findings; verify fixes at the original trust boundary; record accepted risks with owner, rationale, expiry and compensating controls.
9. **Release decision:** no release/ads-readiness PASS with an open critical finding, a known exploitable high-risk tenant/auth/payment flaw, missing required backup/restore evidence, or unverified mandatory controls. Report BLOCKED separately from FAIL and PASS.

Suggested cadence: PR checks on every relevant change; dependency and external-surface checks at least weekly; full internal production review quarterly and after material architecture/security changes; independent penetration testing before high-assurance claims and after major risk-changing changes.

## Vulnerability intake and disclosure

**Required product direction:** vulnerability reports must enter a restricted Avenize admin area operated by River Ways. Do not make an email inbox the primary intake dependency and do not advertise `security@avenize.com` as a working mailbox. The current `public/.well-known/security.txt` still contains that unverified email and is a known defect to correct when the in-app route is implemented and verified.

Required workflow and security properties:
- provide a public `/security/report` (or equivalent stable route) with a minimal form for contact/alias, affected URL or component, severity estimate, description, reproduction steps, and optional sanitized attachments; warn users not to submit customer data, passwords, tokens or other secrets;
- submit to a server-side endpoint that validates and rate-limits requests, safely handles attachments, and stores reports in a dedicated private store; never trust client-side role checks;
- expose a dedicated security-report queue only to explicitly authorized River Ways/Avenize security administrators, with server/database authorization independent of ordinary tenant membership and ordinary admin UI visibility;
- keep report records out of tenant-scoped business lists, search, exports, analytics, public GitHub issues and ordinary audit feeds; redact sensitive values from logs and protect attachment access with short-lived, authorized retrieval;
- assign an opaque tracking ID, record immutable status/assignment/severity/timestamps, retain a private action history, and support acknowledgement/status updates without revealing internal findings;
- prevent reporters from reading other reports or accessing the admin queue; test anonymous submission, spam/rate limits, IDOR, cross-tenant access, role escalation, attachment authorization and notification failures;
- verify that new-report alerts reach a monitored admin notification surface. Email may be an optional later notification, but cannot be the only delivery mechanism until a mailbox is established and tested;
- update `https://avenize.com/security` with the verified reporting route, authorized scope, safe reporting instructions, prohibited testing (social engineering, denial of service, destructive access, or third-party systems), coordinated disclosure and response targets only after they are approved and resourced;
- update `/.well-known/security.txt` to point to the implemented route using a valid Contact URL, with accurate Canonical and Expires fields; do not publish a guessed or nonfunctional endpoint;
- submit a harmless synthetic report end to end, verify admin receipt/permissions/acknowledgement and verify that unauthorized users cannot read it before calling the intake operational;
- acknowledge reports, issue a private tracking ID, triage severity, communicate status, coordinate fixes and disclosure, and retest before closure;
- never ask researchers to send production customer data or publish secrets/exploit details in public issues.

Suggested service targets, to be approved and resourced before publishing: acknowledge within 3 business days; initial triage within 7 business days; provide status updates at least every 14 days while active. These are proposed targets, not current promises.

## Required scorecard output

Each assessment must publish an internal report containing:
- audit date, scope, tester, environment, commit and deployed version;
- 13 layer scores and status counts (PASS/FAIL/BLOCKED/UNVERIFIED/N/A);
- findings by severity, exploitability, affected assets and tenant/data impact;
- test evidence references with secrets and personal data redacted;
- remediation owner, due date, regression test and retest status;
- backup restore result, incident exercise result and external penetration-test status;
- a clear decision: **PASS**, **FAIL**, or **BLOCKED** with reasons.

## Known evidence gaps to carry forward

Prior repository evidence says that full assurance still requires a successful CI run for the relevant merged commit, controlled Cloudflare production promotion and live verification, restore exercise evidence, and an independent penetration test. Prior compliance review also flagged data residency as not implemented/verified and the security-reporting mailbox as unverified. Recheck each item against current evidence before closing it; this document does not assert that any gap has since been resolved.

## Safe operating constraints

- Do not run destructive production tests, data exfiltration, denial-of-service tests, or credential attacks without explicit written scope and authorization.
- Use staging and synthetic data wherever possible.
- Do not expose secrets or detailed exploit steps in public reports.
- Do not change production, merge, deploy, change billing, or incur paid-tool costs as a side effect of an audit without the required approval.
- Keep audit evidence immutable enough to support review; redact sensitive values and restrict access.
