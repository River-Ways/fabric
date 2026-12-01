# Avenize Evaluation Framework

The evaluation registry is the index of measurable product-quality checks. It links each scenario to an existing test command, CI workflow, or explicitly controlled live check.

## Commands

- `npm run avenize:evals:validate` validates registry structure and verifies that referenced scripts, workflows, and evidence targets exist.
- `npm run test:unit` executes deterministic unit and contract tests.
- `npm run security:all` executes the repository's application security gates.
- `npm run avenize:ads-readiness` performs the Ads Readiness Gate, including a live Cloudflare verification. Run only when an authorized live check is intended.
- `npm run test:e2e` executes browser journeys and requires the configured Playwright browsers and local test environment.

## Evidence rules

1. A registry entry is not a passing evaluation. Only a completed run with retained output can be marked PASS.
2. Distinguish source-level checks, local tests, CI evidence, staging evidence, and production evidence.
3. Missing credentials, unavailable services, and unexecuted live checks are BLOCKED or NOT RUN, never PASS.
4. Never use production writes, payments, migrations, or active security probes as routine pull-request checks.
5. QA evidence must be independently reviewed; an implementer cannot self-certify a critical change.
6. AI evaluations must use versioned golden scenarios, explicit expected properties, and human review for subjective or high-impact outputs. No model-based score is introduced until a reproducible dataset and scoring policy exist.

## Current coverage and gaps

The registry links to existing functional, database isolation, security, accessibility, browser journey, performance, and release checks. AI golden-dataset validation and live performance/release checks are identified separately because their execution evidence must be collected deliberately.

This first increment adds an evidence-linked index and a CI integrity check. It does not claim that every product module has been evaluated or that the Ads Gate is ready.

## Module-by-module coverage

`scripts/evals/module-coverage.json` defines 26 product module journeys. Each entry contains a canonical page, route, user outcome, and required verification dimensions. Every module is initially `NOT_EVALUATED`; page existence, imports, and routes are inventory evidence only.

Run `npm run avenize:evals:modules` to audit component/import/route/module-key presence and detect routes that need module-gate review. The audit deliberately reports source presence separately from runtime feature completion. A route without the expected `RequireModule` wrapper is surfaced for review rather than silently certified.

A module can be marked functionally complete only after its user journey has repeatable tests for persisted outcomes, authorization, tenant isolation, error/empty states, and a retained run report, followed by independent QA review. Until then its state remains NOT_EVALUATED, PARTIAL, BLOCKED, or FAIL as evidence dictates.

## Initial static inventory findings

The first source/route inventory found all 26 declared module keys represented by a page import and canonical route. The static route-gate check flags `calendar` and `multi_company` for review because their canonical routes currently use the authenticated app wrapper rather than the expected `RequireModule` helper. This is an entitlement-gate consistency finding, not proof of an exploitable data-access vulnerability; database/RLS and server-side authorization still require separate verification. Do not mark either module complete until the route policy is reviewed and the negative authorization journey is tested.

The inventory does not currently have runtime completion results. All 26 module journeys remain `NOT_EVALUATED` pending repeatable workflow evidence and independent QA.

## Executable checks added in this increment

- `tests/evals/moduleCoverage.test.ts` checks inventory completeness, unique module keys, explicit NOT_EVALUATED state, and minimum evidence dimensions.
- `tests/e2e/module-route-auth.spec.ts` adds an unauthenticated route-protection smoke test for all 26 canonical module routes. It verifies authentication redirection only; it does not prove authenticated entitlement, role scope, tenant RLS, or business workflow completion.
- CI already runs `npm run test:unit` and `npm run test:e2e`; these new checks join those existing commands without adding a paid service or runner.
