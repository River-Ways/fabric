# Avenize Incident Containment Runbook

## Purpose

Contain compromised credentials, abusive automation, tenant-isolation incidents, or suspected AI/tool misuse without relying on the compromised application credential.

## 1. Trigger

Use containment when any of the following is suspected:

- cross-tenant access or IDOR/BOLA
- leaked service/provider credential
- abnormal authentication or AI request velocity
- unauthorized payment, permission, deletion, export, or security action
- CI/CD credential exposure
- malicious prompt injection reaching a privileged tool
- suspicious production deployment

## 2. Immediate containment

1. Stop the affected deployment path; do not redeploy an unverified build.
2. Disable or revoke the affected provider credential at its provider.
3. Revoke active sessions for affected users when identity compromise is suspected.
4. Disable the affected edge function or route if continued execution creates material risk.
5. Preserve audit/security telemetry before destructive cleanup.
6. Record incident time, affected tenant(s), affected identity, route/function, credential class, and first known bad event.

## 3. Credential isolation

Credentials are rotated at the provider, never by copying secrets into source, chat, tickets, logs, or AI context.

Minimum rotation order:

1. CI/CD deployment credentials
2. Supabase service-role/server credentials
3. payment provider secrets
4. email/provider secrets
5. monitoring/webhook secrets

After rotation, verify the old credential is rejected before restoring the affected path.

## 4. Tenant containment

For suspected cross-tenant access:

- freeze the affected privileged operation
- identify the authenticated user and tenant from server-side evidence
- compare requested resource IDs with the user's membership scope
- invalidate any leaked export/download URL or token
- run the tenant-isolation regression suite before reopening the path

## 5. AI/Sarah containment

If Sarah or an AI tool is suspected of executing an unsafe instruction:

- disable the affected tool contract, not the entire application when unnecessary
- require human approval for the affected risk class
- reject prompt-override/disclosure attempts
- inspect tool-call audit records and context snapshots
- confirm that the model cannot obtain service credentials, hidden instructions, or another tenant's data

## 6. Recovery gate

Do not declare recovery complete until:

- compromised credentials are revoked/rotated
- affected sessions/tokens are contained
- tenant isolation is verified
- relevant CI security gates pass
- production smoke/E2E journeys pass
- payment and entitlement state is reconciled if financial actions were involved
- an incident record contains the evidence and corrective action

## 7. Emergency ownership rule

No single application credential should be the only route to containment. Provider-level credential revocation, repository/Vercel access controls, Supabase project controls, and identity/session controls must remain independently actionable.
