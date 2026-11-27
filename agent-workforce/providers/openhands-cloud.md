# OpenHands Cloud executor adapter — pilot specification

Status: **read-only account preflight implemented; account connection and coding execution not yet verified**.

This document defines the first OpenHands Cloud adapter slice for the Avenize workforce. It does not enable autonomous dispatch, provision secrets, grant repository access, or deploy a Worker.

## Important API correction

An earlier draft of this document described `/api/v1/app-conversations`, a Bearer authorization header and asynchronous start-task polling. Those details are **not supported by the current public OpenHands API reference we verified**. Do not implement or call those routes based on the earlier draft.

The current public API reference documents these read-only endpoints using the `X-Session-API-Key` header:

- `GET /api/user/repositories` — list repositories visible to the connected account.
- `GET /api/options/models` — list models configured and available to that account.
- `GET /api/options/agents` — list supported agent types.
- `GET /api/conversations/{conversation_id}` — inspect an existing conversation.
- `GET /api/conversations/{conversation_id}/trajectory` — inspect its trajectory.

Official references:

- https://docs.openhands.dev/api-reference/get-user-repositories
- https://docs.openhands.dev/api-reference/list-supported-models
- https://docs.openhands.dev/api-reference/list-agents
- https://docs.openhands.dev/api-reference/get-conversation
- https://docs.openhands.dev/api-reference/get-trajectory

The public API pages above do not establish a supported conversation-creation endpoint or a complete unattended execution lifecycle. Until that contract is verified against current official documentation or an actual account, this adapter must remain read-only. Do not guess a POST endpoint or dispatch work.

## Read-only preflight implementation

`openhands-cloud-client.mjs` implements:

- Fixed origin `https://app.all-hands.dev`; caller-supplied origins are not accepted.
- Session authentication via `X-Session-API-Key`.
- GET-only calls for repositories, supported models and agents.
- No redirects, no-store caching, a 10-second request timeout and response-shape validation.
- HTTP errors that do not include provider response bodies or request headers.
- A private-repository assertion for exactly `akinsify00511-cpu/fabric`.

The API key is supplied by the runtime environment only. Never hardcode it, commit it, return it in a response, or include it in logs, prompts, issues or evidence. The client has no write or conversation-creation method.

## Owner-side connection

1. Sign in to OpenHands Cloud: https://app.all-hands.dev
2. Connect only `akinsify00511-cpu/fabric` through the GitHub integration. Review the exact GitHub App permissions shown before authorizing.
3. Create or obtain a session API key using the account's current documented UI.
4. Store it only as a secret in a separately scoped coordinator after that coordinator has been reviewed and provisioned. The intended name is `OPENHANDS_CLOUD_API_KEY`.
5. Confirm the account's current free allowance, model/provider selection and any metered charges.
6. Run the read-only preflight. It must report the exact repository as private before any coding pilot is considered.

No API key or GitHub authorization is present in this repository change.

## First pilot and dispatch gate

The first pilot remains a documentation-only task on a disposable branch. However, no agent dispatch can occur until the supported conversation-creation API and lifecycle are established.

Before dispatch is enabled, require all of the following:

- Officially documented conversation-creation method, request schema and authentication header.
- Verified repository and branch selection semantics.
- Verified asynchronous status and terminal-state semantics.
- Verified cancellation, timeout and confirmation behavior.
- Verified PR creation behavior and whether the agent can be restricted to a disposable branch.
- Verified free-tier allowance, model pricing and privacy/data handling.
- A real account-level read-only preflight for the private Avenize repository.
- An isolated execution environment and an independent reviewer.

Do not infer that a `STOPPED` conversation is successful. Current public conversation status includes `STARTING`, `RUNNING` and `STOPPED`; runtime status has separate readiness and error states.

## Coordinator integration requirements

A future Cloudflare Workflow must:

1. Accept only authenticated, schema-valid task envelopes.
2. Check `policy.json` before dispatch.
3. Enforce idempotency, one active lease per task, one workspace per task, bounded retries and a maximum execution deadline.
4. Store only task IDs, provider IDs, statuses, timestamps and sanitized evidence references. Never persist API keys in Workflow payloads.
5. Call the provider using a Worker secret; never expose the key to the agent prompt.
6. Persist provider identifiers before polling, so retries cannot unknowingly create duplicate work.
7. Pause for owner intervention on confirmation requests, policy violations, unclear permissions or approval-required actions.
8. Never merge, deploy, mutate production data, alter billing, rotate secrets or change permissions.
9. Require independent review before moving a task to `ready_for_approval`.
10. Continue to the next eligible task only after the previous task reaches a verified terminal state.

Do not bind the coordinator to the existing application Worker or its production deployment configuration. Any coordinator must be a separately named Worker with separately reviewed configuration and permissions. Do not deploy it until the owner has approved the exact preview-only provisioning plan and cost limits.

## Acceptance test and go/no-go

The adapter remains **not provisioned** until all of the following are independently demonstrated:

- The owner's OpenHands account and GitHub repository connection work.
- The read-only preflight confirms the exact private repository.
- The official conversation-creation and status APIs are verified.
- A disposable-branch task starts through the documented API.
- The agent creates a draft PR on the assigned branch.
- The PR contains exact SHA/tree and honest test evidence.
- A different reviewer reviews that exact commit.
- Coordinator interruption/retry does not dispatch duplicate work.
- The workflow can pause and resume at an approval boundary.
- The task continues while ChatGPT and the owner's computer are offline.
- Current free-tier usage and model costs are confirmed from the account.

Until then, keep `runtime.status=not_provisioned` and `runtime.autonomous_dispatch=false`.
