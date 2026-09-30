---
name: Avenize
description: Avenize is a business operating system whose engineering, security, product, quality, and growth work is coordinated through a governed AI workforce.
slug: avenize
schema: agentcompanies/v1
version: 1.0.0
license: Proprietary
authors:
  - name: Avenize
goals:
  - Finish and continuously verify Avenize as a production-ready business operating system.
  - Close code, security, UX, QA, deployment, and operational gaps with evidence.
  - Reach an ads-ready release without sacrificing security, data integrity, or user trust.
---

# Avenize Agent Company

This company exists to finish Avenize through governed, evidence-based execution.

## Operating rules

1. Work against the Avenize repository and current production state; do not rely on stale claims.
2. Every task must trace to the company goal and have a concrete acceptance test.
3. Agents may implement changes, run verification, and prepare release artifacts, but high-impact production changes require human approval.
4. Never expose or commit secrets.
5. Prefer small, reversible changes with tests and production verification.
6. A task is not done because code exists; it is done when the relevant checks and evidence pass.
7. Preserve Avenize's existing architecture: Vite/React/TypeScript, Supabase, Cloudflare production hosting, and current governance/security controls.
8. Keep customer-facing UX simple, mobile-first, relational, contextual, and understandable to non-technical business owners.
9. Do not silently weaken RLS, authentication, payment controls, auditability, or security gates to make a test pass.
10. When blocked by a required human action, record the exact action and continue all work that does not depend on it.
