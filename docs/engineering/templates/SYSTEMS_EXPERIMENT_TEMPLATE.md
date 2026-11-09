# Systems Experiment Record

**Experiment ID:**  
**Owner:**  
**Date:**  
**Branch / commit / tree:**  
**Status:** PROPOSED / RUNNING / TESTED / DECIDED / BLOCKED

## 1. Avenize question

What real product, security, reliability, scale or developer-experience question are we answering?

## 2. Affected journey and canonical subsystem

- User/business journey:
- Avenize module:
- Canonical table, RPC, event, Worker or service:
- Why this is the correct owner (and not a parallel system):

## 3. Learning source

- Build Your Own X category:
- Tutorial title and URL:
- Author / original project:
- License and reuse assessment:
- Relevant authoritative technical documentation:

## 4. Baseline

- Current implementation and exact source paths:
- Dataset / workload (synthetic unless explicitly approved otherwise):
- Environment and versions:
- Exact commands:
- Raw output / artifact locations and hashes:
- Measured latency, throughput, correctness or failure behavior:
- Known limitations:

## 5. Hypothesis and experiment

- Hypothesis:
- Smallest experiment that can test it:
- Isolation boundary:
- Inputs and fixtures:
- Expected result:
- Cleanup / disposal procedure:

## 6. Adversarial and negative controls

Record applicable tests:
- Positive control:
- Invalid/malformed input:
- Unauthorized identity / cross-tenant attempt:
- Duplicate/retry/replay:
- Concurrency/race:
- Timeout/partial failure/crash:
- Resource exhaustion / oversized input:
- Negative control (deliberately reintroduce the suspected defect):
- Does the negative control fail for the intended reason?

Not applicable must include a reason. A test that never detects the deliberately introduced defect is not evidence for that defect class.

## 7. Results and comparison

| Measure | Existing Avenize baseline | Experiment | Interpretation |
|---|---:|---:|---|
| Correctness | | | |
| Latency / throughput | | | |
| Resource cost | | | |
| Failure recovery | | | |
| Security boundary | | | |

## 8. Decision

Choose one: **ADOPT / ADAPT / DEFER / REJECT**

Rationale:
- Product value:
- Security/privacy impact:
- Reliability/performance impact:
- Operational and maintenance cost:
- Dependencies / license implications:
- Why this does not duplicate a canonical Avenize system:

## 9. If adopted: implementation and proof

- Implementation branch / PR:
- Exact commit SHA:
- Exact tree SHA:
- Files changed:
- Regression tests:
- Security tests:
- Negative-control results:
- Build/typecheck/lint/test commands and raw outcomes:
- Independent review (reviewer and exact SHA):
- Rollback / recovery plan:

## 10. Remaining limitations and owner decisions

List unresolved questions, blocked checks, required approvals and explicit non-actions. Do not label unverified evidence as PASS.
