# Avenize Systems Engineering Lab — Build Your Own X

**Status:** Active engineering programme  
**Reference:** [codecrafters-io/build-your-own-x](https://github.com/codecrafters-io/build-your-own-x)  
**Scope:** Learning, isolated experiments, architecture decisions and evidence-backed improvements  
**Production status:** This programme does not itself authorize production changes.

## 1. Purpose

Use the Build Your Own X collection to deepen the team's understanding of the technologies beneath Avenize. Translate that understanding into better decisions and measurable improvements to the existing product.

The reference repository describes itself as a collection of step-by-step guides for recreating technologies. It is a learning index, not a cohesive framework, production dependency, security certification or application architecture to copy.

**Operating principle: understand → isolate → measure → decide → implement → prove.**

## 2. What this programme is — and is not

It is:
- a curated learning path tied to real Avenize subsystems;
- a place for disposable prototypes and controlled experiments;
- a source of hypotheses to test against Avenize's measured behavior;
- a route from systems knowledge to small, justified production improvements.

It is not:
- a mandate to rewrite PostgreSQL, Redis, a web server, a container runtime or an LLM;
- permission to add dependencies or services without a demonstrated need;
- a substitute for the Product, Excellence, Engineering or Testing constitutions;
- a way to bypass security review, normal branch protections or release gates;
- evidence that a technology is suitable merely because a tutorial demonstrates it.

## 3. Governance and boundaries

1. The Product Constitution remains supreme. The Excellence Constitution, architecture and testing requirements remain binding.
2. Compose on Avenize's canonical systems. Do not create parallel stores, event buses, identity systems, authorization models or workflow engines.
3. Keep experiments isolated from production code and data. Use synthetic fixtures and disposable local/container environments.
4. Do not use production credentials or copy production data into experiments.
5. Review each tutorial's author, source, dependencies, maintenance state and applicable license before reusing any code or material. Prefer learning the concept; do not copy code by default.
6. No new production dependency, schema change, migration, deployment, Cloudflare change, payment action or data write is authorized by this programme. Obtain the normal explicit approval.
7. Do not alter the protected Ads Gate candidate or its PR as part of this workstream.
8. Every adopted change must pass the existing Avenize acceptance and security gates. Learning exercises do not lower those gates.

## 4. Learning-to-engineering lifecycle

Every study item follows this sequence:

1. **Question:** State the real Avenize engineering question. Avoid tutorial-first work without a product or reliability reason.
2. **Baseline:** Inspect the current implementation and collect reproducible measurements.
3. **Source review:** Read the relevant tutorial and inspect the underlying technology's authoritative documentation where needed.
4. **Isolated experiment:** Rebuild only the smallest concept needed, in a disposable workspace with synthetic data.
5. **Break it:** Test malformed input, concurrency, retries, duplicate delivery, partial failure, resource limits and security boundaries as applicable.
6. **Compare:** Measure the experiment against the current Avenize implementation. Record trade-offs, not just wins.
7. **Decision:** Adopt, adapt, defer or reject. A decision record must explain why.
8. **Implementation:** If justified, make the smallest coherent change in a separate branch.
9. **Proof:** Run regression tests, negative controls and relevant performance/security checks. Record exact SHA, tree, commands, environment and raw outcomes.

No production change follows automatically from a successful tutorial or prototype.

## 5. Prioritization

Use this score to rank candidate studies:

- **Business/system impact (1–5):** How much does this affect correctness, security, scale or user value?
- **Evidence of a current gap (0–5):** Is there a measured weakness, not a speculative one?
- **Reuse across modules (1–5):** Does the improvement strengthen multiple Avenize journeys?
- **Risk reduction (1–5):** Does it reduce a material failure or attack class?
- **Effort (1–5):** Estimated effort; lower is better.

Record the score and rationale in the Systems Map. Security and data-integrity risks take precedence over convenience or novelty.

## 6. Completion standard

A study is complete only when its record contains:
- Avenize subsystem and user/business journey affected;
- source/tutorial and author, plus license/reuse review if code is considered;
- current-state baseline and the question being answered;
- isolated experiment instructions and reproducible results;
- positive, failure and negative-control tests where applicable;
- security, privacy, reliability, performance and operational implications;
- adopt/adapt/defer/reject decision with rationale;
- if adopted: implementation PR/commit, regression evidence and exact SHA/tree;
- limitations and follow-up work.

Missing evidence is **UNVERIFIED**, not PASS. A prototype is not production-ready by virtue of working once.

## 7. Initial work sequence

1. Database internals, transaction behavior and storage/indexing concepts.
2. Distributed systems, event delivery, idempotency and recovery.
3. Search, indexing, vector retrieval and RAG.
4. HTTP servers, networking, request boundaries and edge execution.
5. Container isolation and reproducible test environments.

The initial Avenize mapping and first opportunity ranking live in [BUILD_YOUR_OWN_X_SYSTEMS_MAP.md](./BUILD_YOUR_OWN_X_SYSTEMS_MAP.md). Use [the experiment record template](./templates/SYSTEMS_EXPERIMENT_TEMPLATE.md) for each study.

## 8. Reporting vocabulary

Report each increment as: **IMPLEMENTED / FIXED / DISCOVERED / TESTED / DECIDED / REMAINING / BLOCKED / RISKS**.

A useful increment ends with a decision and evidence, not a list of tutorials read.
