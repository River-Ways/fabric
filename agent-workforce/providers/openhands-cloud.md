# OpenHands Cloud executor adapter — pilot specification

Status: **integration prepared; account connection and execution not yet verified**.

This document defines the first cloud-executor adapter for the Avenize workforce. It does not enable autonomous dispatch, provision secrets, grant repository access, or deploy a Worker.

## Why OpenHands Cloud is the first pilot

OpenHands Cloud exposes a V1 REST API for starting and inspecting coding-agent conversations. The repository can be selected explicitly, and the service creates a sandbox for the conversation. This gives us a concrete execution API without requiring the owner's computer or a self-hosted runner.

Official references:

- Cloud API: https://github.com/OpenHands/docs/blob/main/openhands/usage/cloud/cloud-api.mdx
- GitHub integration: https://github.com/OpenHands/docs
- API/automation skills: https://github.com/OpenHands/extensions/tree/main/skills/openhands-api
- SDK and Agent Server: https://github.com/OpenHands/software-agent-sdk

The published free-tier allowance and model charges must be checked in the actual account before sustained use. Open-source licensing does not imply free hosted compute or free model inference.

## Required owner-side connection

1. Sign in to OpenHands Cloud: https://app.all-hands.dev
2. Add only `akinsify00511-cpu/fabric` under GitHub repository access.
3. Review the GitHub App permission request before authorizing. OpenHands' documented integration requests repository contents, issues, pull requests, Actions, commit statuses and workflow permissions. Do not authorize if the displayed scope is broader than required or unacceptable.
4. Create a dedicated API key under Settings → API Keys.
5. Store the key only as a Cloudflare Worker secret named `OPENHANDS_CLOUD_API_KEY`, after the coordinator Worker exists and its scope is reviewed. Never put the key in Git, a GitHub issue, a PR, a prompt, or a log.
6. Confirm the account's current conversation allowance, model/provider selection and any metered charges.

No API key or GitHub authorization is present in this repository change.

## V1 API contract

Base URL: `https://app.all-hands.dev`

Start a conversation:

- Method: `POST`
- Path: `/api/v1/app-conversations`
- Header: `Authorization: Bearer <OPENHANDS_CLOUD_API_KEY>`
- Content type: `application/json`
- Body:

```json
{
  "initial_message": {
    "content": [
      {
        "type": "text",
        "text": "A self-contained, policy-bounded task instruction."
      }
    ]
  },
  "selected_repository": "akinsify00511-cpu/fabric"
}
```

The response is an asynchronous start-task record. Persist its `id`; do not assume the conversation is ready.

Poll startup:

- Method: `GET`
- Path: `/api/v1/app-conversations/start-tasks?ids=<start_task_id>`
- Continue only when status is `READY` and `app_conversation_id` is present.
- Treat `ERROR` as a terminal failure.
- Use bounded polling with backoff and a deadline.

Poll execution:

- Method: `GET`
- Path: `/api/v1/app-conversations?ids=<app_conversation_id>`
- Inspect both `sandbox_status` and `execution_status`.
- Terminal execution states include `finished`, `error`, `stuck`, and `waiting_for_confirmation`.
- `waiting_for_confirmation` is an owner-intervention state, not success.
- Treat sandbox `ERROR` or `MISSING` as failure.

The API documentation describes these endpoints and status values. The adapter must validate response shapes at runtime and must not log authorization headers or secrets.

## First pilot task

Use a deliberately low-risk documentation-only issue on a disposable branch. The task must:

- Read the workforce policy and this adapter specification.
- Create a new documentation file describing the exact pilot execution evidence required.
- Make no changes to application code, dependencies, workflows, Wrangler configuration, secrets, or production resources.
- Open a draft PR only; do not merge.
- Report exact base SHA, head SHA, tree SHA, changed paths, commands actually run, raw test outcomes, and any checks that could not run.
- Stop if the repository is not the expected private repository, the selected branch is not the assigned disposable branch, or a policy boundary is unclear.

The reviewer must be a different agent/session from the author and must review the exact PR head SHA and tree.

## Coordinator integration requirements

The future Cloudflare Workflow must:

1. Accept only authenticated, schema-valid task envelopes.
2. Check `policy.json` before dispatch.
3. Enforce idempotency, one active lease per task, one workspace per task, bounded retries and a maximum execution deadline.
4. Store only task IDs, start-task IDs, conversation IDs, statuses, timestamps and sanitized evidence references. Do not persist API keys or raw secrets in Workflow payloads.
5. Call OpenHands using the Worker secret; never expose the key to the agent prompt.
6. Persist the start-task ID before polling, so a retry cannot unknowingly create duplicate work.
7. Pause for owner intervention on `waiting_for_confirmation`, policy violations, unclear permissions or any approval-required action.
8. Never merge, deploy, mutate production data, alter billing, rotate secrets or change permissions.
9. Require independent review before moving a task to `ready_for_approval`.
10. Continue to the next eligible task only after the previous task reaches a verified terminal state.

Do not bind this coordinator to the existing `fabric` production Worker or its main-only build trigger. Deploy any coordinator as a separate Worker only after its configuration, permissions, free-tier limits and preview-only behavior have been reviewed.

## Acceptance test and go/no-go

The adapter remains **not provisioned** until all of the following are independently demonstrated:

- The owner's OpenHands account and GitHub repository connection work.
- A disposable-branch task starts through the V1 API.
- Startup and execution status are polled and recorded.
- The agent creates a draft PR on the assigned branch.
- The PR contains exact SHA/tree and honest test evidence.
- A different reviewer reviews that exact commit.
- A coordinator interruption/retry does not dispatch duplicate work.
- The workflow can pause and resume at an approval boundary.
- The task continues while ChatGPT and the owner's computer are offline.
- Current free-tier usage and model costs are confirmed from the account.

Until then, keep `runtime.status=not_provisioned` and `runtime.autonomous_dispatch=false`.
