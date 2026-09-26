# Avenize Continuous Closeout Protocol

## Purpose

This repository is being closed out as one continuous execution program. Work advances automatically from one stage to the next only after the current stage has been implemented, tested, deployed where applicable, live-verified, and evidenced.

## Non-negotiable completion rule

A stage is **CLOSED** only when all applicable conditions are true:

1. Source implementation is present on `main`.
2. Automated verification has passed.
3. Required deployment has completed.
4. Production/live behavior has been verified where the stage requires it.
5. Security and tenant-isolation implications have been checked.
6. Regression checks have passed.
7. Evidence is recorded in the launch/readiness documentation.

A source-only change is never treated as production certification.

## Continuous execution order

1. Production and launch blockers
2. Global business architecture
3. Global money, tax and currency
4. Localization and internationalization
5. Mobile, offline and device readiness
6. API, event and integration architecture
7. AI, MCP and business intelligence
8. Growth, marketing and revenue engine
9. Enterprise security, privacy and compliance
10. Industry packs and ecosystem
11. Final global certification

## Execution loop

For each stage:

`AUDIT -> IMPLEMENT -> TEST -> DEPLOY -> LIVE VERIFY -> FIX -> RE-TEST -> CLOSE -> NEXT STAGE`

The execution owner must not stop merely because a feature, pull request, migration, build, or local test has completed.

## User-only actions

Actions that genuinely require the owner, an external account console, private credentials, a physical device, a legal/commercial acceptance, or another capability unavailable to the engineering environment are deferred until all executable engineering work surrounding them has been completed.

They are collected into the final handoff rather than requested piecemeal.

## Stage 1 current gate

Stage 1 remains open because production evidence still requires:

- reachable authoritative `app.avenize.com` delivery;
- one real production payment transaction and settlement/webhook/entitlement evidence;
- production authentication matrix;
- production RLS attack suite;
- physical mobile/device certification;
- final SEO/content and support runbook evidence.

The source-side gates must continue to be hardened while these external/live dependencies remain open. No paid-acquisition GO decision may be inferred from source-only evidence.

## Production authority

Cloudflare is the authoritative web delivery layer for `avenize.com` and `app.avenize.com`. Vercel is not the production serving target.

The controlled production workflow must remain consistent with the actual deployment policy. Documentation must never claim an automatic deployment mechanism when the repository's authoritative workflow is manual, or vice versa.

## Evidence standard

Use exact commit SHAs, test outputs, deployment identifiers, live HTTP behavior, database evidence, and device evidence where applicable. Never convert an expected result into a verified result.
