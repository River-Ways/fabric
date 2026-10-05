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
