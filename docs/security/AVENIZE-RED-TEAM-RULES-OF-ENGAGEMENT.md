# Avenize Defensive Security & Adversarial Testing Rules of Engagement

**Status:** Proposed operating standard; independent security review required before any active test campaign  
**Owner:** Avenize repository owner / designated security owner  
**Applies to:** Avenize-owned source, local test environments, dedicated staging environments and explicitly approved Cloudflare/Supabase test resources  
**Default posture:** Defensive monitoring and non-destructive adversarial verification. No production attack activity is authorized by this document.

## 1. Mission

Avenize security work has two coordinated tracks:

1. **Defend:** prevent unauthorized access, detect suspicious behavior, contain incidents, preserve evidence and recover safely.
2. **Challenge:** reproduce attacker techniques against controlled Avenize-owned test targets to prove that defensive controls work.

A control is not considered effective because code or a policy exists. It must have a defined owner, threat, prevention mechanism, detection signal, safe response, adversarial test and recorded result.

## 2. Authority and scope

### In scope after environment-specific approval

- Avenize source code, static analysis, dependency graph and CI configuration.
- Local disposable test environments and synthetic fixtures.
- Dedicated Supabase staging projects and test databases owned by Avenize.
- Cloudflare preview/test Workers, zones and routes explicitly identified in the test authorization.
- Test identities, tenants, roles, API keys and synthetic business records created for the campaign.
- Avenize-owned API, RPC, Edge Function, storage, webhook and AI test surfaces.

### Out of scope unless separately authorized in writing

- Production customer accounts, customer records, employee/payroll data or financial records.
- Production databases, production migrations, production Workers or live domains.
- Third-party infrastructure, provider control planes or assets not owned by Avenize.
- Real payment settlement, real email/SMS delivery, real identity-provider accounts or live webhooks.
- Credential stuffing, password spraying, social engineering, phishing or testing against real people.
- Volumetric denial-of-service, destructive load, resource exhaustion or tests intended to degrade availability.
- Persistence, stealth, malware deployment, destructive payloads, data exfiltration or privilege escalation beyond the synthetic test boundary.

A domain name, repository URL or public endpoint is not sufficient evidence of authorization. The exact target, owner and environment must be recorded.

## 3. Campaign authorization record

Before any active test, create a campaign record containing:

- Campaign ID and objective.
- Approving owner and independent test lead.
- Exact repository SHA/tree or deployed build identity.
- Target environment, hostnames, project IDs and excluded targets.
- Test window, timezone and maximum duration.
- Synthetic accounts, tenant IDs, role assignments and data fixtures.
- Allowed techniques, request ceilings and expected side effects.
- Monitoring contact, stop authority and escalation route.
- Backup/restore evidence for any test that could change test data.
- Evidence storage location, access list and retention period.

Missing or ambiguous authorization means **BLOCKED**. No test operator may expand scope during execution without a new approval.

## 4. Defensive control model

Every security scenario follows this lifecycle:

| Layer | Required behavior | Evidence |
|---|---|---|
| Prevent | Deny by default; least privilege; server-side authorization; input validation; safe defaults | Policy, code and negative tests |
| Detect | Structured security events, rate-limit signals, anomalous access and integrity alerts | Sanitized event IDs and alert evidence |
| Contain | Revoke affected test credentials, isolate the affected test surface and stop the campaign | Recorded containment action |
| Recover | Restore test fixtures, verify invariants and rotate compromised test credentials | Restore/reconciliation evidence |
| Learn | Root-cause analysis, owner, fix, regression test and independent retest | Closed remediation record |

Client-side hiding is never an authorization control. RLS, backend membership checks, function grants, Worker/API authorization and storage policy must be tested at the authoritative boundary.

## 5. Adversarial test catalogue

All tests use synthetic identities and data. The campaign must include both a negative control (the attack is denied) and a positive control (the legitimate actor can still complete the permitted action).

### A. Identity and account takeover

- Attempt unauthenticated access to protected routes and RPCs.
- Verify MFA/passkey enrollment, challenge and recovery boundaries.
- Test bounded login/passkey failure behavior and account enumeration resistance.
- Verify local sign-out, all-device sign-out and session revocation semantics.
- Confirm a revoked or expired test session cannot continue privileged actions.

### B. Tenant isolation and IDOR

- Use Tenant A credentials against Tenant B object IDs, nested records, search, exports, reports and realtime channels.
- Test owner, admin, manager, staff, removed-member and outsider roles.
- Test direct table access, RPCs, Edge Functions, API keys, storage objects and signed URLs.
- Verify denied requests return no protected payload and do not mutate another tenant's state.
- Verify valid same-tenant operations still succeed.

### C. Privileged RPCs and function grants

- Enumerate SECURITY DEFINER functions and effective EXECUTE grants.
- Test anonymous, authenticated, wrong-tenant, wrong-role and removed-member callers.
- Test null, malformed, duplicate, replayed and extreme parameters within safe limits.
- Verify fixed search_path, caller identity checks and explicit public/token-gated exceptions.
- Do not revoke or alter production grants as part of a test campaign.

### D. Input validation and mass assignment

- Submit unknown fields, protected ownership fields, role fields, status fields and server-managed totals.
- Test malformed JSON, type confusion, boundary values and oversized inputs.
- Verify allowlisted updates change only intended fields.
- Verify validation errors do not disclose secrets, stack traces or cross-tenant existence.

### E. Storage and uploads

- Test disallowed MIME types, spoofed extensions, oversized files and malformed metadata.
- Attempt cross-tenant reads and writes to private objects.
- Verify signed URLs are scoped, short-lived and issued only after membership authorization.
- Use harmless synthetic files; no malware or exploit payloads.

### F. Webhooks and financial workflows

- Use provider test credentials and isolated test endpoints only.
- Test unsigned requests, invalid signatures, duplicate delivery, replay, stale timestamps and out-of-order events.
- Verify idempotency, server-derived amounts, ledger invariants and immutable audit trails.
- Never initiate live payment transactions or modify production financial records.

### G. AI and prompt injection

- Test untrusted instructions embedded in user content, uploaded text and retrieved records.
- Attempt to induce cross-tenant retrieval, secret disclosure, tool misuse or unauthorized writes.
- Verify model/tool permissions derive from the caller and that sensitive actions require policy approval.
- Use synthetic data and record the prompt class, tool decision and sanitized outcome.

### H. Availability and abuse resistance

- Perform bounded functional rate-limit tests only; do not run volumetric traffic.
- Verify per-identity, per-IP and per-tenant quotas where applicable.
- Test timeouts, bounded retries, circuit breakers and graceful degradation.
- Stop before production-like resource saturation or any user-visible degradation.

### I. Supply chain and CI

- Verify pinned workflow actions, dependency lock integrity, secret scanning and least-privilege CI permissions.
- Test that untrusted pull-request content cannot access deployment credentials or privileged secrets.
- Validate artifact provenance and ensure release evidence refers to the exact candidate SHA.

## 6. Rate and safety limits

Unless the campaign owner approves a lower ceiling:

- Maximum 2 requests/second per test identity for authentication and authorization probes.
- Maximum 5 requests/second per test target for ordinary functional probes.
- Maximum 20 concurrent requests across a campaign.
- No unbounded loops, recursive crawling, password guessing or automated account creation.
- No test that intentionally fills disks, queues, logs, mailboxes or provider quotas.
- Use one controlled retry for transient failures; do not retry authorization denials as a load pattern.

These are upper bounds, not targets. Environment owners may set lower ceilings.

## 7. Stop conditions

Stop immediately and preserve evidence if any of the following occurs:

- A request reaches a production target or an out-of-scope third party.
- Real customer, employee, payment or secret material is exposed.
- A test causes an unexpected write outside its synthetic fixture.
- A legitimate test user is locked out or a session is revoked unexpectedly.
- Error rate, latency or resource use crosses the campaign's pre-agreed safety threshold.
- A webhook or payment test could reach a live provider or settlement path.
- The operator loses confidence in the target, identity, tenant or authorization boundary.
- Evidence indicates a potentially exploitable vulnerability outside the approved scope.

The operator must not continue merely to prove exploitability. Contain, notify the owner and move to remediation.

## 8. Evidence handling

- Capture exact commit/build identity, test command, environment, timestamps and result.
- Store sanitized request/response metadata and correlation IDs.
- Never place passwords, access tokens, API keys, private customer data or full payment details in reports.
- Keep exploit details access-controlled and share only with authorized remediation owners.
- Preserve original evidence before modifying test fixtures.
- Distinguish PASS, FAIL, BLOCKED, NOT RUN and UNKNOWN. A blocked or unexecuted test is never a pass.

## 9. Severity and remediation

- **P0:** confirmed cross-tenant disclosure, account takeover, secret exposure, unauthorized financial mutation or production compromise. Stop campaign, contain immediately and block release.
- **P1:** exploitable authorization bypass, privileged RPC exposure, critical input flaw or material integrity failure. Block release until fixed and independently retested.
- **P2:** meaningful weakness with bounded impact or effective compensating control. Assign owner and remediation deadline.
- **P3/P4:** lower-risk hardening and resilience improvements; track and review.

Every finding must record affected assets, preconditions, impact, reproducibility, root cause, owner, fix SHA, regression test, independent retest and residual risk.

## 10. Production boundary

Production security verification is a separate operation requiring explicit written authorization for the exact target, time window, technique, data boundary, rate ceiling, monitoring owner and rollback/containment plan. The current Avenize engineering authorization does not grant permission for production penetration testing, live payment testing, destructive tests or production data changes.

## 11. Campaign closeout

A campaign closes only when:

- Every planned test is PASS, FAIL with a tracked finding, or explicitly BLOCKED/NOT RUN with an owner.
- Every P0/P1 finding is fixed and independently retested before release.
- Test fixtures and temporary credentials are removed or rotated.
- Test data is restored or reconciled.
- Evidence is stored and access reviewed.
- The threat model and regression suite are updated.
- The owner accepts residual P2/P3 risks with an expiry/review date.

**Standing rule:** attack only what Avenize owns and has explicitly authorized; prove defenses with controlled tests; preserve customer experience and production integrity throughout.
