---
name: security-verification
description: Threat-model and verify security-sensitive changes with positive and negative controls.
---

Identify assets, actors, trust boundaries and entry points. Separate authentication from authorization. Test same-tenant allow and cross-tenant deny, anonymous and non-member controls. For Postgres inspect RLS enablement, permissive policy OR composition, grants, function owner, SECURITY DEFINER search_path and EXECUTE privileges. For payments/webhooks verify signature, replay/idempotency, amount/currency/reference binding and server-authoritative transitions. Check sensitive fields in responses, logs and exports. Use isolated fixtures; never probe production destructively. Map applicable OWASP ASVS controls to evidence and mark untested NOT VERIFIED.