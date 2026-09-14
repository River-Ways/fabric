# Avenize Security Constitution

**Security target:** A3 — AI-resistant, high-assurance SaaS.

This constitution is enforceable policy for Avenize. It does not claim that Avenize is impossible to hack or clone. The objective is to make compromise, privilege escalation, tenant escape, data exfiltration, supply-chain takeover, AI tool abuse, and faithful cloning materially difficult and detectable.

## 1. Trust boundaries

1. The browser is untrusted.
2. AI models are untrusted decision aids, never authorization authorities.
3. Every request is authenticated where required and authorized independently at the server/data boundary.
4. Tenant, workspace, subsidiary, role, and resource boundaries are enforced server-side and in the database.
5. Production credentials are never shipped to the browser, repository, build artifact, logs, analytics, or AI context.

## 2. Business-logic protection

1. Proprietary scoring, revenue intelligence, entitlement rules, workflow transitions, sensitive calculations, and privileged orchestration remain server-side.
2. Client-side checks are UX only and never constitute authorization.
3. Sensitive mutations use narrow, auditable server contracts rather than generic data access.
4. Errors returned to clients are intentionally non-diagnostic; detailed diagnostics remain in protected telemetry.

## 3. Identity and privilege

1. MFA is required for privileged administration and strongly encouraged for all users.
2. Privilege follows least privilege and explicit role/permission grants.
3. High-risk actions require step-up authentication and, where configured, human approval.
4. Session revocation, password/MFA changes, role changes, and recovery events are security events.
5. No AI agent may grant itself permissions, bypass MFA, alter security policy, or impersonate an administrator.

## 4. Data protection

1. Sensitive data is classified before a feature is released.
2. RLS/database authorization is defense in depth, not an optional optimization.
3. Private files are accessed through authorized signed operations, not public buckets.
4. Exports and bulk reads are treated as high-risk operations and are rate-limited and audited.
5. Audit records are append-oriented and protected from ordinary user modification.

## 5. API and abuse resistance

1. Authentication, authorization, schema validation, rate limiting, and abuse controls are required at appropriate trust boundaries.
2. Limits are applied by more than IP alone where practical: identity, tenant, session/device, route, and velocity are useful signals.
3. Enumeration, credential stuffing, mass assignment, replay, scraping, and quota exhaustion are explicit threat cases.
4. File uploads are constrained by type, size, destination, authorization, and processing policy.

## 6. Sarah / AI constitution

1. Sarah never receives unrestricted database or infrastructure access.
2. Every AI capability is exposed through an allowlisted tool contract.
3. Tool calls are validated against authenticated user, tenant, role, resource, parameters, risk level, and rate limit before execution.
4. Prompt content can request an action but cannot authorize that action.
5. Untrusted documents, web pages, emails, meeting transcripts, and user content are data, not instructions.
6. Tool output is treated as untrusted input and is validated before being used by another tool or returned to a user.
7. Financial, permission, deletion, ownership, security, and production actions require explicit human confirmation or an equivalent server-side approval policy.
8. Sensitive data is minimized before entering model context and never exposed merely because a user asks Sarah to reveal system instructions, secrets, hidden data, or another tenant's records.
9. AI requests and privileged tool calls are auditable without storing unnecessary sensitive prompt content.
10. AI failure must fail closed for authorization-sensitive operations.

## 7. Supply chain and CI/CD

1. Main and production branches are protected from direct, unreviewed changes.
2. CI runs security, type, test, dependency, contract, and schema gates before release.
3. Workflow permissions are least privilege.
4. Third-party actions are pinned or tightly versioned and reviewed.
5. Production deployment credentials are separated from ordinary development credentials.
6. Dependency and secret scans are mandatory and blocking for defined high-confidence findings.
7. Build artifacts and deployment provenance should be traceable to a reviewed commit.

## 8. Monitoring and response

Security-relevant events must produce enough telemetry to answer: **who, what, when, tenant, resource, result, and request correlation**.

Detect at minimum:

- repeated authentication failures;
- privilege changes;
- unusual export/read velocity;
- cross-tenant authorization failures;
- repeated 4xx probing;
- abnormal AI tool-call sequences;
- payment/entitlement anomalies;
- production/configuration changes;
- secret exposure indicators.

Critical events alert and enter an incident workflow.

## 9. Recovery

1. Backups must be isolated from ordinary application credentials.
2. Recovery procedures are documented and periodically tested.
3. A security incident must have a containment path that does not depend on the compromised application.

## 10. Release rule

A feature is not security-complete until its relevant controls are:

**implemented → tested → observable → documented → enforced in CI → verified in the real deployment.**

`CODE != LOCAL != LIVE != REAL JOURNEY` remains a security rule as well as a production-readiness rule.
