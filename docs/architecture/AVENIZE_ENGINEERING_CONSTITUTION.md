# Avenize Engineering Constitution

## 1. Product architecture

Avenize is a global Business OS. The architecture must remain:

- tenant-safe;
- permission-aware;
- mobile-first;
- localization-first;
- API-first;
- observable;
- auditable;
- offline-capable where the workflow requires it;
- reversible;
- understandable to non-technical business users.

## 2. External technology policy

Every external project or standard is classified before adoption:

- ADOPT — directly becomes part of the platform;
- INTEGRATE — remains an external service/system;
- REFERENCE — architecture/pattern only;
- PROTOTYPE — evaluated behind a controlled boundary;
- REJECT — does not fit Avenize's security, licensing, UX or architecture requirements.

Do not import entire ERP/CRM/billing systems into the core merely because they solve an adjacent problem.

## 3. Standards direction

Where appropriate, prefer established standards over proprietary Avenize-specific protocols:

- OpenAPI for HTTP API contracts;
- AsyncAPI for asynchronous API contracts;
- CloudEvents for event envelopes;
- OpenTelemetry for observability;
- OpenFeature for feature flags;
- ICU/CLDR/Intl for localization;
- OAuth/OIDC/SAML/SCIM for identity and enterprise federation;
- WCAG 2.2 AA for accessibility;
- MCP for permission-aware AI tool interoperability.

## 4. Security boundaries

Supabase RLS remains a database enforcement boundary. A higher-level authorization layer may be introduced only after an explicit compatibility/security evaluation.

AI, integrations, webhooks, background jobs and public endpoints must never become alternate paths around tenant isolation.

## 5. Money boundaries

Avenize billing and the customer's business finance are separate domains.

Payment providers are adapters, not the financial architecture.

All financial operations must account for currency, precision, tax, rounding, idempotency, reconciliation, refunds and auditability.

## 6. Global business model

Global support means more than translation. Country, region, locale, timezone, currency, tax regime, legal entity, operating unit and location must be explicit configuration where relevant.

No Nigeria-specific assumption may silently become global business logic.

## 7. AI execution policy

AI may understand and recommend broadly, but consequential actions require explicit permission, authorization, appropriate confirmation, auditability and safe failure behavior.

AI must not bypass existing application permissions.

## 8. Release policy

Implemented is not certified.

Certified means:

source -> automated tests -> deployment -> live verification -> regression evidence.

Paid acquisition is permitted only when the launch gate explicitly says so based on current evidence.
