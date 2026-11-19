# Avenize Godmode — Platform Assurance and Continuous Improvement

**Status:** implementation charter / feature-branch proposal  
**Branch:** `feat/avenize-godmode-platform-assurance`  
**Base:** `main`  
**Method:** ASD-STE100-style plain-language workflow: Understand → Plan → Implement → Test → Fix → Verify → Record → Continue.

## 1. Mission

Godmode is Avenize's governed platform-improvement control plane. It coordinates work that improves customer outcomes, platform trust, product quality, and delivery reliability. It is not a single security scanner or an unrestricted autonomous agent.

**Primary outcomes**
1. Customers can complete important business tasks easily and reliably.
2. Customer data stays private and tenant boundaries remain enforced.
3. The platform is available, fast, accessible, and understandable.
4. Product capabilities solve real customer problems and work end to end.
5. Support issues and customer feedback become prioritised, verified improvements.
6. Engineering work closes with reproducible evidence, not status claims.

## 2. Work domains

| Domain | What Godmode must improve | Required evidence |
|---|---|---|
| Customer experience | Onboarding, task success, usability, accessibility, help content | User-journey tests, support themes, accessibility checks, task completion measures |
| Customer satisfaction | Feedback intake, complaint themes, response quality, recurring defects | Privacy-safe feedback records, response/resolution times, recurrence trends |
| Security and privacy | Authentication, authorisation, tenant isolation, RLS, secrets, data lifecycle | Adversarial tests, database policy tests, secret/dependency scans, independent review |
| Reliability | Errors, uptime, recovery, background jobs, integrations | Health checks, error budgets, failure/recovery tests |
| Performance | Core journeys, API/database latency, frontend load, scale | Reproducible benchmarks and defined budgets |
| Product completeness | CRM, Projects, Finance, HR, Connect, Meetings, Automations, Sarah and other modules | Acceptance criteria, end-to-end tests, workflow evidence |
| AI and automation | Correctness, safe tool use, approval boundaries, cost and latency | Evaluation sets, permission tests, traceable decisions, cost measurements |
| Delivery and governance | Backlog, dependencies, CI, release readiness, documentation | Exact commit/tree, commands, artifacts, review and gate results |

## 3. Operating loop

For each work item:

1. **Understand:** state the customer or platform problem and affected journey.
2. **Plan:** define scope, owner, dependencies, risk, acceptance criteria and rollback.
3. **Implement:** make the smallest complete change on an isolated branch.
4. **Test:** run focused tests, then relevant regression and security suites.
5. **Fix:** diagnose reproducible failures, repair them and rerun affected tests.
6. **Verify:** check the exact candidate commit; use a reviewer who did not author the change for high-risk work.
7. **Record:** attach commands, outcomes, artifacts, exact commit SHA and tree SHA.
8. **Continue:** select the next unblocked item. Do not stop after an audit when a safe, authorised implementation is possible.

A task is **DONE** only when acceptance criteria pass and required evidence is attached. A task is **BLOCKED** only when the blocker, evidence, owner/action and next step are recorded. Missing evidence is **NOT VERIFIED**, never PASS.

## 4. Prioritisation

Use this order unless a live incident requires immediate response:

1. P0 security, privacy, data-loss, tenant-isolation or availability risks.
2. P1 customer journey failures and critical workflow defects.
3. P1 release and data-integrity blockers.
4. High-volume customer pain and support recurrence.
5. Reliability and performance degradation.
6. Product gaps with validated customer value.
7. Improvements, polish and technical debt.

Prioritise by customer impact, severity, affected users, likelihood, recurrence, confidence and effort. Do not use vanity metrics as a substitute for customer outcomes.

## 5. Customer feedback loop

- Collect feedback only through approved product/support channels.
- Use `schemas/godmode-customer-feedback.schema.json` as the canonical metadata contract and `scripts/godmode-feedback-contract.mjs` to validate records before any future ingestion.
- Store only redacted summaries and opaque source references in Godmode. Do not copy raw message bodies, email addresses, phone numbers, credentials, payment data or sensitive customer details into issues, logs, model prompts or portfolio artifacts.
- Reject unknown fields. A valid contract is not permission to ingest or store data; the source system, consent basis, access policy, retention period and human owner must also be approved.
- Group feedback into themes and affected journeys; preserve links to the authorised source record.
- Acknowledge and triage urgent complaints. Assign a human owner for customer communication.
- Convert recurring or high-impact themes into engineering work with measurable acceptance criteria.
- After release, verify that the affected journey improved. Track recurrence and customer-reported resolution.
- Do not infer satisfaction from usage alone. Combine task success, direct feedback, support resolution and reliability measures.
- Use `schemas/godmode-journey-metric.schema.json` and `scripts/godmode-journey-metrics.mjs` for aggregate journey metrics. Require at least 10 observations in a reported group. This is a minimum suppression rule, not a guarantee of anonymity.
- Accept only aggregate counts and duration measures. Do not accept customer IDs, user IDs, email addresses, message text or arbitrary cohort labels. Do not persist raw events in Godmode.

## 6. Security engine responsibilities

Strix is one specialised security-assessment engine in this system. It does not own the entire quality programme.

- Use pinned, reviewed Strix source versions and pinned dependencies.
- Keep repository assessment separate from live-target assessment.
- Live testing requires an explicit allowlisted target, documented scope, rate limits and approval.
- Do not expose LLM/API secrets in logs or artifacts.
- Treat scanner output as findings to reproduce and triage, not automatic proof of exploitability.
- High-risk findings require code/database evidence and independent review.
- Preserve safe, read-only defaults. Never run destructive tests against production.

Other controls remain necessary: CodeQL/static analysis, dependency and secret scanning, database/RLS tests, application tests, accessibility checks, performance checks and independent review.

## 7. Autonomy and safety boundaries

Godmode may, within an explicitly approved isolated development scope and only when `scripts/godmode-autonomy-policy.mjs` returns ALLOWED:
- inspect repository state and open work;
- create branches and draft pull requests;
- implement code and tests;
- run local or isolated test environments;
- repair reproducible failures;
- update work registers and attach evidence;
- continue to the next safe, unblocked task.

Godmode must **not** autonomously:
- deploy or change production;
- apply production database migrations or write production data;
- merge pull requests or push to protected branches;
- alter billing, subscriptions, payment settings or execute live transactions;
- contact customers, send campaigns or publish content;
- run live security tests without explicit target and scope approval;
- change secrets, access controls or external integrations;
- waive a required security, privacy, independent-review or release gate.

Require human approval for irreversible actions, customer communications, live testing, production access and release decisions. A human approval must identify the exact action and target.

## 8. Evidence contract

Every completed work item records:

- stable work-item ID and customer/platform outcome;
- priority, risk, owner and dependencies;
- acceptance criteria and test plan;
- exact full commit SHA and Git tree SHA;
- commands and environment versions;
- pass/fail/blocked/not-verified result for each check;
- links or hashes for logs and artifacts;
- author and independent reviewer (where required);
- remaining limitations and follow-up work.

Evidence from different commits or trees must not be combined. The collector verifies the exact base and head commit SHA and tree SHA. It accepts check runs only when their `head_sha` matches the PR head. A CI job that never starts is an infrastructure blocker, not a test failure or pass.

The portfolio report ranks P0/P1 items only from explicit priority labels. It also surfaces security/privacy work and failed or blocked PR verification, with links to the source work item. Missing or malformed API records are excluded or marked NOT VERIFIED; they must not create a PASS.

## 9. Measures

Use baselines and trends; do not invent targets before measuring current performance.

- Customer: task completion, onboarding completion, time to first value, support first-response and resolution time, repeat complaint rate, customer-reported resolution.
- Trust: confirmed security defects by severity, tenant-isolation regression results, time to remediate, privacy incidents, secret exposure.
- Quality: escaped defects, change failure rate, regression rate, flaky tests, unresolved P0/P1 issues.
- Reliability: availability, error rate, recovery time, queue/job failures.
- Performance: p50/p95/p99 latency and key journey load time.
- Delivery: lead time, cycle time, verified completion rate, blocked age and evidence completeness.
- AI: task success, unsafe-action refusal, human override rate, latency and cost per successful task.

## 10. Implementation sequence

1. Inventory existing GitHub workflows, the ADS Gate command centre, Strix, red-team skill, security battery, issue/PR labels and current product work registers. Reuse existing controls; do not create competing registries.
2. Define one canonical Godmode work-item schema and status vocabulary. Link, do not duplicate, existing issues and PRs.
3. Add a read-only portfolio/status collector for GitHub issues, PRs, checks, workflow runs and runner-allocation evidence. Bind every PR report to the exact base/head commit and tree. Reject check evidence with a missing or different head SHA.
4. Define and test privacy-safe contracts for customer feedback and aggregate journey metrics. Do not connect live sources or persist customer data until source permissions, consent, retention and access controls are approved.
5. Rank open work from explicit P0/P1 labels and security/privacy domains. Link each blocker to its source issue or pull request. Do not infer a priority from the title.
6. Add a branch-only autonomy policy and test its action boundaries before connecting it to any automation.
7. Add policy-controlled task planning and branch-only implementation workflow.
8. Integrate test, security, accessibility, performance and customer-journey evidence.
9. Add independent-review and release certification gates.
10. Pilot on a small, low-risk workflow; measure usefulness and false positives before expanding autonomy.

## 11. Initial pilot exit criteria

The pilot is complete only when it can:
- identify a real open work item and its dependencies;
- explain the customer/platform outcome it protects;
- create or update an isolated draft implementation;
- run the required checks or clearly report infrastructure blockers;
- distinguish PASS, FAIL, BLOCKED and NOT VERIFIED correctly;
- attach exact-SHA evidence;
- require independent review for high-risk changes;
- stop before every prohibited action;
- select the next safe task without losing the unresolved backlog.

## 12. Relationship to existing Avenize work

- Reuse the ADS Gate command centre as the release-certification authority; Godmode must not create a competing release verdict.
- Reuse Strix for scoped security assessment, not general product quality.
- Reuse existing security battery, database tests, tenant-isolation controls and CI workflows.
- Link to existing product PRs and workstreams. Do not duplicate their implementation or claim draft work is complete.
- Keep production release authority separate from development autonomy.

**Initial state:** branch-only Godmode foundation. The GitHub portfolio collector, privacy-safe feedback metadata contract, aggregate journey-metric contract, branch-only autonomy policy, policy CLI and allowlisted local test executor are implemented as proposals. The executor runs only the fixed Godmode test suite. It is not connected to an AI agent or general-purpose task executor. No customer-source integration, customer-data persistence or production action is authorised by this document.