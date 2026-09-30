# Avenize Incident Response Runbook

## Detect
Capture timestamp, affected surface, business/account identifiers, request/session context and relevant audit references without copying secrets.

## Contain
Revoke sessions, disable compromised credentials, rotate secrets, disable affected integrations, pause risky automation, block abusive traffic and stop malicious deployments as appropriate.

## Determine blast radius
Identify affected tenants, resources, records, credentials, deployment versions and time window.

## Eradicate
Patch the vulnerable boundary, remove persistence, rotate credentials and redeploy from a known-good source.

## Recover
Restore only when required. Verify migrations, RLS, authorization, payments, storage and critical journeys.

## Notify
Follow applicable contractual and legal notification requirements. Preserve evidence before destructive cleanup.

## Learn
Record root cause, failed control, regression test and owner. Add the regression to the permanent ASAL-5 gate.

### Playbooks
Account takeover; database exposure; storage exposure; forged payment webhook; malicious deployment; AI/tool abuse; dependency compromise.
