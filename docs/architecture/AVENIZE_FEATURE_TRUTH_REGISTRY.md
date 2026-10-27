# Avenize Feature Truth Registry — Current Baseline

**Baseline date:** 2026-10-27  
**Repository:** `akinsify00511-cpu/fabric`  
**Baseline branch:** `main`  
**Baseline commit:** `19ab766caaa02ce6f5bd78696a328b428f47030e`  
**Route source:** `src/App.tsx` blob `26279ea4144d386c3379478e7fc5c11f48899354`  
**Status:** Initial source-backed inventory; **not** a production-readiness certification.

## Purpose

This registry exists so product questions are answered from recorded evidence rather than conversation fragments or assumptions. It joins the existing feature registries and readiness artifacts instead of pretending that one stale document is authoritative.

## What I found in the repository

1. `src/App.tsx` declares **181 route elements** at the baseline commit. The route inventory is recorded in `governance/route-capability-inventory.json`. It includes public/standalone routes, nested application routes, redirects/aliases and fallback routes. It is a route inventory, not a count of complete features.
2. `governance/feature-registry.json` contains **7 records**. Its schema requires feature, domain, route, database, permissions, status and tests. Several statuses are conditional or blocked, not a blanket claim of readiness.
3. `governance/standalone-feature-registry.json` contains **7 major feature records**: Operational Intelligence, CRM, Meetings, Payments, Revenue Intelligence, Projects/Tasks and Organogram/People. It marks them partial and identifies missing capabilities such as discovery, escalation, import/export, notifications, reporting or production observability.
4. `AVENIZE_FEATURE_READINESS_MATRIX.md` is dated 2026-08-29 and makes broad OK claims for many features, while also recording blocked deployment and end-to-end journeys.
5. `docs/FEATURE_REVIEW.md` contains older reports of hardcoded/demo-only or partial pages (including Dashboard, CRM, Tasks, Reports, People and others). It is not safe to treat these old findings as current without checking current source.
6. `docs/architecture/SUBSYSTEM_INVENTORY.md` is dated 2026-08-24 and explicitly describes a code-side/deploy-gated distinction, but its status statements are historical.
7. `GLOBAL_PRODUCT_GROWTH_READINESS.md` (2026-09-26) records important global product gaps and contradictions, including end-to-end multi-currency accounting, localization coverage, data residency, offline/mobile workflows, enterprise SSO/provisioning, and production evidence.
8. `DEPLOY.md` says the production serving path is Cloudflare Workers for the web app, with Supabase providing database, authentication, Edge Functions, Storage and Realtime. Vercel is not the authoritative production serving path. This must still be reconciled with the approved candidate and live environment before a deployment claim.

## Critical finding: Avenize has inventories, but they do not yet provide one reliable answer

The repository already contains multiple registries and audits. The problem is not simply the absence of a registry. The problem is **coverage, freshness, conflicting status claims, and evidence linkage**.

A feature can appear in a page, a migration, an old readiness matrix, or a standalone-feature list without being complete in the currently deployed application. Therefore, this baseline does not upgrade any feature to “working” or “customer ready” merely because it has a route or source file.

## Required status model

Every feature must be tracked separately across these dimensions:

| Dimension | Allowed evidence-backed conclusion |
|---|---|
| Source | Present, partial, missing, deprecated, or unknown |
| User workflow | End-to-end tested, partial, failed, or not tested |
| Backend/data | Contract and persistence verified, partial, failed, or not verified |
| Authorization | Role and cross-tenant behaviour tested, failed, or not verified |
| Environment | Exact deployed version and dependencies verified, blocked, or unknown |
| Production journey | Real journey verified, failed, blocked, or not run |
| Customer readiness | Ready only when required evidence for that feature exists; otherwise not certified |

Do not compress these dimensions into a single green status. Record the test run, artifact, environment, commit SHA and verification date. Any relevant code, migration, configuration or deployment change invalidates affected evidence.

## Existing sources to reconcile — do not silently discard

- `governance/feature-registry.json`: existing governance-consumed feature registry.
- `governance/standalone-feature-registry.json`: major-feature depth and mini-product capability standard.
- `governance/route-capability-inventory.json`: route-level baseline generated from `src/App.tsx`.
- `AVENIZE_FEATURE_READINESS_MATRIX.md`: historical readiness matrix requiring re-verification.
- `docs/FEATURE_REVIEW.md`: historical source-level audit requiring re-verification.
- `docs/architecture/SUBSYSTEM_INVENTORY.md`: historical subsystem overview requiring re-verification.
- `GLOBAL_PRODUCT_GROWTH_READINESS.md`: product/market gap baseline requiring reconciliation.
- `LAUNCH_GATE.md` and `docs/operations/ADS_READINESS.md`: release gates remain authoritative for advertising release decisions; this registry cannot override them.

## Initial product-level findings to investigate

These are **known questions/gaps from repository evidence**, not claims that every item is currently broken:

1. **Onboarding conflict:** old feature review describes partial onboarding while a later matrix marks it OK. Re-run signup → business creation → first meaningful action with safe test accounts.
2. **Dashboard/CRM/Tasks/Reports conflict:** old review reports demo data or local-only CRUD; later readiness claims are stronger. Inspect current components and trace actual data calls and persistence before declaring them complete.
3. **Email, AI and meeting capture:** historical matrices identify credential/deployment-dependent paths. Verify current edge-function deployment, secrets/configuration without exposing secret values, and real delivery/capture journeys.
4. **Payments:** distinguish Avenize subscription checkout from each customer's own invoicing/collections. Test sandbox lifecycle, webhook signature/replay handling, idempotency, ledger, entitlement updates and recovery; real-money testing requires explicit approval.
5. **Global finance:** verify base/transaction currencies, immutable FX snapshots, rounding, taxes, refunds/chargebacks, payout reconciliation and reporting. A currency selector alone is not multi-currency accounting.
6. **Localization:** count actual localized routes, emails, PDFs, errors, dates/numbers and RTL support; locale codes alone do not establish localization coverage.
7. **Organization hierarchy:** prove parent/subsidiary scoping, entity-specific access and consolidated reporting with synthetic multi-entity fixtures.
8. **Mobile/offline:** distinguish responsive web from native mobile readiness, signed release artifacts, real-device tests, offline queue and conflict handling.
9. **Security/operations:** maintain current evidence for tenant isolation, public API abuse protection, file upload safety, key rotation, backup restore, recovery targets, incident handling and live production verification.
10. **Capacity:** no concurrency claim is certified by route inventory or a homepage smoke test. Use a safe staging test and publish workload, VUs, duration, error rate, p50/p95/p99, throughput, database pressure and test artifact.

## Execution order

1. Resolve workspace/candidate truth and select the current source SHA to assess; this baseline is from `main` and may not be the current ads candidate.
2. Reconcile the route inventory with the actual router, navigation and feature registries; classify redirects, aliases, admin-only paths and routes that do not represent standalone features.
3. Trace each important user journey through UI → service/RPC/Edge Function → database and authorization → tests → deployed environment.
4. Replace stale claims with precise statuses and evidence; keep source, local tests, deployed state and real-journey results separate.
5. Prioritize P0 release/security defects, then core activation journeys, then UX/depth gaps and post-launch enhancements.
6. Add a repeatable validator so every new feature must update its registry evidence. Do not weaken existing governance or ads gates.
7. Keep the release **NO-GO** until its independent release blockers and required live verification are closed.

## Limits of this baseline

This is a first-pass repository baseline built from the currently accessible GitHub `main` snapshot and prior Avenize conversation context. It does not claim that all 181 routes were manually inspected, that live Supabase/Cloudflare state was queried, or that any real customer workflow was exercised. Those claims require separate evidence. The registry should be refreshed from the approved candidate and tested systematically.
