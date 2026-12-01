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
