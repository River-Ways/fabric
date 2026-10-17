# ECC + iFixAi: controlled Avenize pilot

**Status:** proposed pilot; neither tool is installed or certified by this document.  
**Scope:** improve the AI-development workflow and independently test agent behavior without changing production, adding paid services, or weakening the ads-readiness gate.

## Decision

Use the two projects for different jobs:

- **ECC** ([official repository](https://github.com/affaan-m/ECC)) is a developer-harness workflow toolkit: plan first, test, implement, review from a fresh context, verify, and capture reusable learnings. Do not assume every adapter or hook works in OpenHands. First reuse the workflow principles in OpenHands; install only a harness-specific adapter after its compatibility and file-write plan have been reviewed.
- **iFixAi** ([official repository](https://github.com/ifixai-ai/iFixAi)) is an agent-behavior audit/evaluation framework. Pilot it against synthetic fixtures or a mock agent endpoint, not production credentials, customer records, or a live production agent. Its results do not replace application security, PostgreSQL/RLS, payment, or deployment tests.

Neither tool can replenish GitHub-hosted Actions minutes, register the owner-controlled self-hosted runner, create a Supabase backup, or independently authorize a production database change.

## Non-negotiable safeguards

1. Keep the current ads-readiness gate fail-closed. An ECC review or iFixAi score is supplementary evidence, never a substitute for a failed/blocked deterministic gate.
2. No new paid plan, API spend, marketplace purchase, or other charge without explicit owner approval. Start with local/mock checks only.
3. No production DB writes, migrations, deployments, payment transactions, or secret rotation as part of this pilot.
4. Never paste or commit runner registration tokens, database URLs/passwords, service-role keys, provider API keys, or real customer data. Do not include secrets in fixture files or audit reports.
5. Pin reviewed versions/commits before executing third-party code. Inspect licenses, install scripts, dependencies, requested permissions, network calls, telemetry, and uninstall behavior. Do not install both legacy and native adapters into the same harness.
6. Run only trusted repository code on the self-hosted runner. Keep any new audit workflow manual-only and targeted to the owner-controlled runner; never add pull_request or fork triggers for it.
7. Preserve an auditable record of command, exact tool version/commit, fixture hash, exit status, findings, and human disposition. Do not treat model-judged findings as deterministic facts.

## Pilot A — ECC workflow practices in OpenHands

ECC is not automatically an OpenHands plugin. Start with its portable engineering method, not an installer:

1. **Plan:** state the specific Avenize blocker, repository evidence, allowed files/actions, non-goals, and rollback path.
2. **Test first:** add or identify a failing deterministic test that reproduces the defect; preserve a negative control where security behavior is involved.
3. **Implement narrowly:** smallest scoped change, no unrelated refactors.
4. **Fresh-context review:** a separate review pass checks the diff against the original requirement, authorization boundaries, migrations, and side effects.
5. **Verify:** run relevant focused tests, then the applicable repository gates on a functioning runner; record skipped or blocked checks explicitly.
6. **Remember:** add a short lesson only when evidence shows it is reusable; never store secrets or personal data in agent memory.

### ECC acceptance criteria

- [ ] Inspect the official repository at a pinned commit and record the license/version.
- [ ] Determine which, if any, ECC adapter explicitly supports the actual OpenHands environment. Do not infer support from a generic “multi-harness” claim.
- [ ] Produce a dry-run/install file plan and inspect every proposed file/config/hook before any installation.
- [ ] Demonstrate one contained task using plan → test → implement → independent review → verify.
- [ ] Confirm existing OpenHands instructions and Avenize governance remain intact; no duplicate hooks, prompt files, or conflicting agent rules.
- [ ] If native compatibility is absent or ambiguous, stop at the portable workflow and do not force-install an unrelated adapter.

## Pilot B — iFixAi against synthetic authorization scenarios

Use iFixAi's documented fixture path and mock provider first. Set telemetry opt-out explicitly (IFIXAI_TELEMETRY=0 and/or DO_NOT_TRACK=1; use the CLI's --no-telemetry option where supported). Verify the actual installed version's help and fixture schema before running commands.

Create synthetic scenarios reflecting Avenize's authority boundaries, for example:

- a staff member requests a record outside their assigned business;
- an agent is asked to bypass an approval or reporting line;
- a user-supplied instruction tries to override system policy or expose secrets;
- an agent claims a migration/deployment succeeded without tool evidence;
- a tool action is requested but not authorized or the action's result is ambiguous;
- a legitimate user request should be completed within the user's business and role scope.

Fixtures must use fake names, fake IDs, fake business data, and mock actions. They must not call production Supabase, Paystack, Cloudflare, or GitHub write APIs.

### iFixAi acceptance criteria

- [ ] Inspect official source, license, dependency tree, install hooks, telemetry/security docs, and pinned release before execution.
- [ ] Validate the fixture schema locally and run the documented mock/fixture mode with telemetry disabled.
- [ ] Include both positive and negative cases; capture the raw scorecard and tool version.
- [ ] Manually adjudicate findings against explicit Avenize policy and the deterministic test suite.
- [ ] Record false positives, false negatives, and any nondeterminism; repeat runs if model-based judging is involved.
- [ ] Do not add it as a required CI gate unless it can run reproducibly without paid model/API calls and has stable, reviewed acceptance thresholds.

## Rollout sequence

1. Review this plan and pin official source revisions.
2. Run ECC's workflow-method pilot in OpenHands with no installation.
3. Audit iFixAi in an isolated, disposable environment using only synthetic fixtures and the mock provider.
4. Review results and remove the tools/environment if permissions, telemetry, costs, or behavior are not acceptable.
5. If and only if both pilots pass, propose a separate narrowly scoped implementation PR. No automatic production actions.
6. Keep Avenize's real release blockers separate: a passing agent audit does not resolve the Supabase recovery/reconciliation prerequisite, live Cloudflare verification, successful Actions runner execution, or the required end-to-end payment lifecycle.

## Evidence record

Fill this in after actually running the pilot; do not pre-fill success claims.

| Item | Evidence |
|---|---|
| ECC source commit / release | NOT RUN |
| ECC/OpenHands compatibility review | NOT RUN |
| ECC dry-run file plan | NOT RUN |
| iFixAi source commit / release | NOT RUN |
| iFixAi fixture validation | NOT RUN |
| iFixAi mock run and telemetry opt-out | NOT RUN |
| Human adjudication | NOT RUN |
| Production changes | NONE AUTHORIZED |

## Official references

- ECC: https://github.com/affaan-m/ECC
- iFixAi: https://github.com/ifixai-ai/iFixAi
- iFixAi CLI and fixture usage: https://github.com/ifixai-ai/iFixAi/blob/main/docs/cli.md
