---
name: Avenize Production Closeout
description: Close every remaining engineering, security, UX, QA, deployment, payment, and launch-readiness gap required for Avenize production and marketing launch.
schema: agentcompanies/v1
slug: production-closeout
goal: ../COMPANY.md
---

# Avenize Production Closeout

## Repository

- URL: https://github.com/akinsify00511-cpu/fabric
- Primary ref: main

## Workstreams

1. **Engineering integrity** — application correctness, contracts, migrations, integrations, and regressions.
2. **Security** — OWASP ASVS-aligned controls, auth/session/cookies, secrets, dependency security, RLS, auditability.
3. **Product & UX** — mobile-first workflows, navigation, onboarding, empty/error/loading states, accessibility, design-system consistency.
4. **Quality & release** — unit, E2E, UX, production browser verification, deployment verification, rollback readiness.
5. **Payments & monetization** — checkout, fee handling, webhooks, reconciliation, attribution, entitlement transitions.
6. **Launch** — SEO/AEO/GEO, analytics/consent, email/marketing readiness, production-domain verification, ads gate.

## Execution loop

Discover → prioritize → implement → test → inspect production → record evidence → review → merge → redeploy → reverify.

Do not close a task merely because a local test passes when the task affects production infrastructure.
