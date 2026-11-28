# Avenize Agent Engineering Harness

Status: Adopted
Scope: agent execution, browser verification, memory, security, research, diagrams and evidence.

## Mission
Every agent change follows an evidence-first lifecycle:

Orient → Trace → Plan → Implement → Test → Browser Verify → Security Verify → Diff Review → Deploy Verify → Record Evidence.

AI output is never proof of success.

## Capability contract
Each specialist capability declares:
- objective;
- allowed inputs;
- allowed tools;
- risk class;
- tenant/authorization boundary;
- expected evidence;
- deterministic verification;
- human-approval boundary.

## Browser verification
Browser/computer-use is an external side effect. Consequential actions require approval where policy requires it. UI work is not closed until the real route is opened, the rendered DOM is inspected, key interactions are exercised, and visual evidence is captured.

## Memory
Use existing Avenize memory as the system of record. Memory must be business-scoped, purpose-scoped, attributable, confidence-aware, optionally time-bounded and deletable. Source-of-truth records override memory.

## Security
Security review must cover authentication, authorization, tenant isolation/RLS, secrets, input validation, API exposure, webhooks, dependencies, browser actions and sensitive data handling. Findings use PASS, FAIL, WARNING, NOT VERIFIED or HUMAN REQUIRED.

## Research
Scientific/research agents must distinguish source-confirmed facts, inference and uncertainty. Claims require provenance. Research output must not silently become business truth.

## Diagrams
Generated diagrams are views over authoritative business data. They must identify their source and timestamp and must not become an authorization or business-data source of truth.

## Closeout gate
A task is CLOSED only when:
1. implementation exists;
2. relevant tests pass;
3. browser journey is verified where applicable;
4. security/tenant boundaries are checked;
5. deployment/runtime behavior is verified where applicable;
6. evidence is recorded;
7. unresolved uncertainty is explicitly listed.

## Failure protocol
Do not repeatedly retry the same failed approach. After two failed attempts, inspect logs/source, change approach, or escalate a blocker.

## Evidence format
Every agent report separates:
- SOURCE-CONFIRMED
- TEST-CONFIRMED
- BROWSER-CONFIRMED
- SECURITY-CONFIRMED
- INFERRED
- UNRESOLVED


## Concise execution and implementation protocol

Use short, direct technical language based on ASD-STE100 principles. This is an internal adaptation, not a claim of formal ASD-STE100 compliance.

For every implementation workflow:

1. **Orient:** Read the relevant source, contracts, tests, and repository instructions.
2. **Trace:** Find the real caller, data path, permissions, and affected modules.
3. **Implement:** Make the smallest complete code change. Do not replace implementation with recommendations.
4. **Test:** Run the focused test and relevant regression checks.
5. **Fix:** If a check fails, inspect the cause, change the implementation, and rerun it. Do not weaken the test.
6. **Verify:** Check security, tenant isolation, runtime behavior, and UI behavior where relevant.
7. **Review:** Inspect the final diff and exact commit.
8. **Close:** Record commands, results, evidence, and unresolved risks.
9. **Continue:** Move to the next ready workflow. Do not repeat completed work without new evidence.

### Obstacle handling

Do not stop at the first error. Classify it as code, test, configuration, tooling, permission, or external dependency. Fix causes within scope and authority. After two failed attempts using the same approach, inspect the source and logs and change approach. Continue independent work while an external blocker remains. Escalate only the exact owner action that is required.

### Required implementation evidence

A task is not CLOSED because an audit passed or a report was written. It is CLOSED only when:
- the requested implementation exists;
- focused tests pass;
- relevant regression and security checks pass;
- browser verification is complete for UI changes;
- evidence is tied to the exact commit;
- unresolved items are listed.

Use the status format: `FOUND`, `FIXED`, `VERIFY`, `STATUS`, `NEXT`. Never report an unrun check as passed.
