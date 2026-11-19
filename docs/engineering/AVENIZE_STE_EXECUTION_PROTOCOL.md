# Avenize Development Execution Protocol

**Status:** Proposed repository standard  
**Scope:** All Avenize application, platform, infrastructure, security, design-system, and release workflows  
**Writing method:** ASD-STE100-inspired plain language. This is an internal adaptation, not a claim of formal ASD-STE100 compliance.

## 1. Objective

Complete verified work with less communication overhead.

Use this execution cycle:

**Understand → Implement → Test → Fix → Verify → Record → Continue**

Do not stop after an audit when the task requires a fix. Convert each actionable finding into implementation work.

## 2. Work rules

1. Read the relevant code, tests, contracts, and project instructions before you edit.
2. Confirm the target branch and exact base commit.
3. Define the expected result and the smallest safe change.
4. Implement the change. Do not write a status report in place of code.
5. Run focused tests first. Run the required wider checks before closeout.
6. If a check fails, identify the cause, fix it, and run the check again.
7. Check nearby callers, permissions, data contracts, and regression risk.
8. Record the exact commit, commands, results, and remaining risks.
9. Close the workflow only when its acceptance criteria pass.
10. Then start the next ready workflow. Do not repeat completed work without new evidence.

## 3. Obstacle handling

When an obstacle occurs:

1. Capture the exact error and the step that failed.
2. Decide whether the cause is in code, configuration, test data, tooling, permissions, or an external service.
3. Fix causes that are within the task scope and available authority.
4. Retry with the smallest relevant test.
5. If the obstacle remains, try a safe alternative that preserves the acceptance criteria.
6. Continue with independent work while the blocked item waits.
7. Mark an item **BLOCKED** only when progress requires an unavailable permission, secret, account action, external service, hardware, or decision.
8. State the exact owner action needed to remove the block.

Do not hide a failure, weaken a test to make it pass, skip a required check, or report an unverified result as complete.

## 4. Verification rules

- Separate **implemented**, **tested**, **independently reviewed**, and **released**. These are different states.
- Report commands and observed results. Do not infer a pass from a successful build alone.
- Use isolated, repeatable test data. Remove test residue or use unique fixtures.
- Add a negative control for critical security and regression tests when practical.
- Test both allowed and denied access paths for authorization changes.
- Check tenant isolation, role boundaries, error handling, idempotency, and data integrity where relevant.
- Do not claim independent review when the author reviewed their own change.
- Tie all evidence to the exact commit SHA and tree. Do not mix evidence from different commits.
- If a check cannot run, report **NOT RUN** and state why.

## 5. Security and change boundaries

- Never expose secrets, tokens, credentials, personal data, or production records in logs or reports.
- Do not use production credentials for local tests.
- Do not run destructive commands or production data changes as a shortcut.
- Do not deploy, merge, push, run production migrations, change billing, or perform live payment transactions without explicit authorization for that action.
- Preserve existing access controls. Do not weaken policies or tests to make a workflow pass.
- Use least privilege and review the full impact of database, authentication, payment, and tenant-isolation changes.

## 6. Workflow closeout

A workflow is **CLOSED** only when all applicable items below are true:

- [ ] Acceptance criteria are met.
- [ ] Code and configuration changes are complete.
- [ ] Focused tests pass.
- [ ] Required regression, type, lint, build, and security checks pass.
- [ ] Relevant negative and authorization tests pass.
- [ ] No known blocker is hidden.
- [ ] Evidence identifies the exact commit SHA.
- [ ] Documentation and operational notes are updated.
- [ ] Required independent review is complete.

If an item does not apply, state why. If an item is blocked, keep the workflow open.

## 7. Short status format

Use this format for each workflow:

```text
WORKFLOW: <name>
STATUS: CLOSED | IN PROGRESS | BLOCKED
CHANGE: <what changed>
VERIFY: <command> — PASS | FAIL | NOT RUN
EVIDENCE: <commit SHA / test result>
NEXT: <next action>
BLOCKER: <exact owner action, if any>
```

Keep routine updates short. Include detail only when it helps someone make a decision or reproduce a result.

## 8. Standard execution instruction

> Inspect the relevant implementation. Confirm the target and acceptance criteria. Implement the required change. Run the relevant tests. Fix failures and rerun them. Check security, permissions, contracts, and regressions. Record exact evidence against the commit. Close the workflow only when its criteria pass. Continue to the next ready workflow. Do not stop at recommendations when a safe implementation is possible. Do not cross authorization boundaries.

## 9. Avenize workflow coverage

Apply this protocol to:

- Ads Gate, release readiness, and security remediation
- Marketing site and application redesign
- Brand Hub and design-system work
- CRM, Projects, Finance, HR/People, and team collaboration
- Sarah AI, agents, and automation
- Database, API, integrations, and infrastructure
- Testing, observability, documentation, and operations

This protocol improves execution and communication. It does not replace engineering judgment, repository-specific instructions, required reviews, or release controls.
