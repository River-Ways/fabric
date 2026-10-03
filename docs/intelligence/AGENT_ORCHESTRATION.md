# Avenize Agent Orchestration Contract

Status: implemented foundation
Cost policy: no paid dependency added.

## Why this exists
Avenize already uses an inspect → implement → verify → close discipline. Specialist-agent patterns from open-source agent libraries are useful when converted into explicit roles, handoffs and gates rather than imported as a runtime framework.

## Pipeline
Discovery → Strategy → Build → Evidence QA → Reality Check → Release/Operate

### Discovery
Market Intelligence Researcher, Product Strategist, UX Architect.

### Strategy
Product Strategist, Backend/Data Architect, UI/Brand Guardian, Security Engineer.

### Build
Frontend Engineer, Backend/Data Architect, specialist implementer.

### Evidence QA
Evidence QA validates behavior, browser UX, accessibility and regression risk.

### Reality Check
Reality Checker challenges unsupported claims and blocks closure when critical evidence is missing.

### Release/Operate
Analytics/Revenue Specialist, Growth/CRO Specialist, Infrastructure/Security specialists as required.

## Parallelism
Parallel work is allowed only when tasks have independent write surfaces or are explicitly review-only. Shared files/components require a single owner or coordinated handoff.

## Canonical artifacts
- Task brief
- Acceptance criteria
- Handoff package
- Evidence ledger
- Decision log
- Risk register
- Verification result

## Failure handling
FAIL → identify evidence-backed cause → targeted remediation → re-run failed checks.
After three failed remediation cycles, escalate rather than looping indefinitely.

## Production boundary
This contract is documentation/agent guidance. It does not introduce a new orchestration framework, hosted agent service or paid dependency into Avenize.
