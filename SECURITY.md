# Security Policy

Avenize treats security issues as high priority.

## Reporting
Report suspected vulnerabilities privately through the security contact configured for this repository. Do not disclose suspected vulnerabilities publicly before coordinated remediation.

## Scope
Authentication, authorization, tenant isolation, payments, private storage, AI/Sarah actions, meetings, APIs, integrations, dependencies and deployment infrastructure are in scope.

## Verification standard
Avenize uses OWASP ASVS 5.0.0 Level 3 plus the internal ASAL-5 profile. A control is considered closed only when implemented, enforced, tested and verified as appropriate.

## Secrets
Never include passwords, access tokens, private keys, service-role keys or payment/webhook secrets in an issue or pull request.
