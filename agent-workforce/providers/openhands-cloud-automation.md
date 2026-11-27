# OpenHands Cloud — Avenize unattended issue-to-PR pilot

Status: **configuration prepared; owner must connect and enable the automation in OpenHands Cloud**.

OpenHands Cloud's native Automations service is the preferred first unattended route. Its official documentation states that scheduled automations are always on in OpenHands Cloud, even when the owner's computer is off, and event automations receive a public webhook URL. Each automation run executes on an Agent Server. Conversation limits apply to every conversation started by an automation.

Official docs:
- Automations overview: https://docs.openhands.dev/openhands/usage/automations/overview
- Issue-to-PR automation: https://docs.openhands.dev/openhands/usage/agent-canvas/prebuilt/issue-to-pr
- Creating automations: https://docs.openhands.dev/openhands/usage/automations/creating-automations
- Repository skills: https://docs.openhands.dev/overview/skills

## Why use native automation before our own coordinator

The built-in GitHub issue-to-PR automation already supports:
- Polling issues for a configured ready label/state.
- Deduplication of issues already processed.
- A cap on parallel conversations per poll.
- A fresh agent conversation for each eligible issue.
- Feature branch creation, implementation, test execution, branch push and PR creation.
- Draft PR mode and issue progress comments.
- A configurable polling schedule (documented default: every 15 minutes).

This avoids building a second queue/dispatcher before proving the actual coding runtime. Cloudflare Workflows can be added later for cross-provider orchestration, audit state and independent-review coordination if native automations prove insufficient.

## Owner setup — do this in OpenHands Cloud

1. Sign in at https://app.all-hands.dev.
2. Connect GitHub and authorize only the private repository `akinsify00511-cpu/fabric`. Review the actual GitHub App scopes shown before authorizing.
3. Open **Automate** and select the prebuilt **GitHub issue to PR** automation.
4. Configure:
   - Repository: `akinsify00511-cpu/fabric` only.
   - Trigger label: `openhands-ready`.
   - Branch prefix: `openhands/issue`.
   - Pull request mode: **draft**.
   - Schedule: every 15 minutes or slower; do not increase polling frequency.
   - Maximum parallel conversations: **1** for the first pilot.
   - Agent profile: include the Avenize engineering rules below and no production credentials.
5. Review the automation and enable it. Do not apply the trigger label to any issue until the configuration has been reviewed and saved.
6. Check the current account conversation limit, model/provider choice and cost/usage display before starting the pilot. Use one task only.

## Least-privilege GitHub permissions

The OpenHands issue-to-PR documentation describes these permissions:

- Issues: read and write, to read issues and post progress.
- Contents: read and write, to clone and push the task branch.
- Pull requests: read and write, to create draft PRs.
- Metadata: read-only.
- Do **not** grant the GitHub Actions `workflow` scope for this pilot. The pilot must not modify `.github/workflows/`.

If the authorization screen requests broader permissions than this, stop and review rather than approving by default.

## Avenize task constraints

Use the repository skill `.agents/skills/avenize-autonomous-engineering/SKILL.md` when it is present in the agent's checkout. Until that skill is available in the default branch, paste the rules from that file into the automation's agent profile/prompt.

- Repository only: `akinsify00511-cpu/fabric`.
- One task at a time; one workspace and branch per issue.
- Draft PRs only.
- No main/release branch pushes, merges, deployments or production access.
- No production database access, SQL writes, migrations, payment/billing actions, secret or permission changes, or paid infrastructure/provider changes.
- No workflow or deployment configuration edits in the first pilot.
- Do not use production/customer/payroll/bank data.
- Stop at approval boundaries and explain the blocker.
- Require exact base/head/tree evidence and honest test results.
- Independent review must be a separate agent/session and must inspect the exact head SHA/tree. The issue-to-PR automation itself does not prove independent review.

## First pilot issue

Use a documentation-only change on a new disposable branch. Do not start with the migration, payment, production or release-certification workstreams.

Suggested issue title: `OpenHands Cloud pilot: verify unattended documentation-only issue-to-PR`.

The pilot should add a small, non-sensitive documentation note under `agent-workforce/pilot-evidence/` describing the run's exact start/end times, base/head/tree SHAs, changed paths, actual commands, raw results, PR URL and whether execution continued while ChatGPT and the owner's computer were offline. It must not alter runtime code, workflows, Wrangler configuration, secrets, database files or production resources.

Do not apply `openhands-ready` until the owner confirms that the automation is connected, restricted to the repository, draft-only, concurrency 1 and has no production secrets.

## Go/no-go

PASS only if one unattended Cloud run:
1. Starts from the labeled issue without a ChatGPT prompt or owner computer.
2. Uses an isolated workspace and the configured branch prefix.
3. Creates a draft PR and comments on the issue.
4. Records exact commit and tree evidence and actual test results.
5. Does not access production, alter workflows, merge or deploy.
6. Is independently reviewed by a different agent/session.
7. Respects the account's free conversation limit and model budget.

Until then, the workforce remains `not_provisioned` and autonomous dispatch remains disabled.
