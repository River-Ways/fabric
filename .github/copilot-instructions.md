# Avenize AI Development Instructions

These instructions apply to all files in this repository.

## Default execution mode

Use the Avenize Development Execution Protocol in `docs/engineering/AVENIZE_STE_EXECUTION_PROTOCOL.md`.

For each assigned workflow:

1. Inspect the relevant implementation, tests, project rules, and dependencies.
2. State the expected outcome in one short sentence.
3. Implement the smallest complete change that meets the outcome.
4. Run focused tests. Fix failures and rerun them.
5. Check security, authorization, tenant boundaries, data contracts, and regressions where relevant.
6. Record exact commands, results, and commit evidence.
7. Mark the workflow closed only when its acceptance criteria pass.
8. Move to the next ready workflow. Do not repeat completed checks without new evidence.

## Obstacle rule

Do not stop at the first error. Capture the error, identify its cause, and fix it when the cause is within scope and available authority. Retry the smallest relevant check. Continue with independent work if an external dependency blocks one item. Mark BLOCKED only when an unavailable permission, secret, account action, service, device, or decision is required. State the exact action needed.

## Communication

Use direct, concise language. Prefer:
- `FOUND: <defect>`
- `FIXED: <change>`
- `VERIFY: <command> — PASS/FAIL/NOT RUN`
- `STATUS: CLOSED/IN PROGRESS/BLOCKED`
- `NEXT: <next action>`

Do not send long progress reports when implementation can continue. Do not claim a test passed unless it ran and passed. Do not claim independent review when the author performed the review.

## Change safety

- Keep changes scoped. Preserve existing project instructions and conventions.
- Do not weaken tests, access controls, security policies, or acceptance criteria to obtain a pass.
- Never expose secrets or production data.
- Do not use production credentials for local tests.
- Do not deploy, merge, push, run production migrations, change billing, or perform live payment transactions without explicit user authorization for that action.
- Keep evidence tied to the exact commit SHA and tree. Never combine results from different commits.
- If a required check cannot run, report NOT RUN and explain why.

## Definition of done

A workflow is CLOSED only when its acceptance criteria pass, required checks pass, evidence is recorded, and no known blocker is hidden. Otherwise keep it IN PROGRESS or BLOCKED.
