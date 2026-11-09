# Build Your Own X → Avenize Systems Map

**Programme:** [Avenize Systems Engineering Lab](./BUILD_YOUR_OWN_X_SYSTEMS_ENGINEERING_LAB.md)  
**Reference collection:** [codecrafters-io/build-your-own-x](https://github.com/codecrafters-io/build-your-own-x)  
**Baseline:** Repository documentation and package manifest inspected at the start of this workstream. This map is an initial hypothesis map, not a claim that each subsystem has been benchmarked.

## 1. Avenize context

Avenize is a Vite + React + TypeScript business application, using Supabase/PostgreSQL and Row-Level Security, with Cloudflare Workers and Static Assets for production delivery. The product includes CRM, projects, finance/accounting, inventory, people, chat, knowledge, automations, webhooks, reporting and AI assistance.

The Systems Lab must strengthen this architecture by composition. It must not introduce duplicate databases, event systems, permission models or workflow platforms.

## 2. Initial learning map

| Build Your Own X subject | Avenize subsystem / journey | What to understand | Safe experiment boundary |
|---|---|---|---|
| Database | Supabase/PostgreSQL; finance, accounting, inventory, people | Transactions, indexes, query plans, isolation, constraints, storage and recovery | Disposable PostgreSQL with synthetic multi-tenant fixtures |
| Distributed systems / Kafka-like systems | business_events, webhooks, automations, notifications, integrations | Delivery guarantees, ordering, idempotency, retries, backpressure, dead-letter handling | Local event simulator; never send real customer/provider events |
| Search engine | Knowledge Base, CRM, global business search | Inverted indexes, tokenization, ranking, incremental indexing, access-filtered results | Synthetic documents and tenant-scoped search corpus |
| Vector database / RAG / AI model | Sarah, business memory and knowledge retrieval | Embeddings, chunking, retrieval quality, provenance, prompt-injection boundaries and evaluation | Synthetic documents; measure retrieval and tenant isolation |
| Web server / network stack | Cloudflare Worker, REST APIs, webhooks, browser-to-edge journeys | HTTP semantics, timeouts, streaming, caching, request validation, abuse controls | Local Worker/dev server and synthetic requests |
| Docker / containers | local CI, test harnesses, isolated security experiments | Namespaces, cgroups, filesystem/network isolation, image provenance and reproducibility | Disposable containers with no production secrets or privileged mounts |
| Git / command-line tools | contributor workflow, migration and release evidence | Object model, diffs, provenance, deterministic tooling | Temporary repositories and test fixtures |

## 3. Five highest-value opportunities

These are priorities for investigation, not confirmed defects. Each must be validated against the current code and measured behavior before implementation.

### Priority 1 — Database correctness and query behavior

**Why first:** Finance, accounting, inventory, payroll/people and tenant data depend on PostgreSQL correctness. A subtle transaction, isolation or indexing issue can affect many business journeys.

**Study:** [Build Your Own Database](https://github.com/codecrafters-io/build-your-own-x#build-your-own-database).

**Avenize questions:**
- Which high-volume user journeys have measured slow or unstable queries?
- Are transaction boundaries and isolation assumptions explicit for money, inventory and concurrent updates?
- Are indexes justified by query plans and real query shapes?
- Do database tests use realistic tenant fixtures and prove both authorized success and cross-tenant denial?

**Experiment:** Build a tiny disposable key/value or page/index prototype only to understand storage and indexing trade-offs; compare concepts against PostgreSQL EXPLAIN (ANALYZE, BUFFERS) on synthetic data. Do not replace PostgreSQL.

**Evidence:** Baseline query plan, data volume, latency distribution, index/write cost, transaction tests and tenant-isolation negative control.

### Priority 2 — Event delivery, idempotency and recovery

**Why second:** Avenize connects modules through events, webhooks and automations. Duplicate delivery, retries and partial failure can create duplicate business consequences or silent gaps.

**Study:** [Distributed Systems](https://github.com/codecrafters-io/build-your-own-x#build-your-own-distributed-systems).

**Avenize questions:**
- Are event identity and idempotency keys stable across retries?
- What happens after a process crashes between a business write and event acknowledgement?
- Are ordering requirements explicit per aggregate or journey?
- Can failed work be replayed safely and observed?

**Experiment:** Local event broker/simulator with duplicate, reordered, delayed and dropped messages; use synthetic business events.

**Evidence:** At-least-once duplicate test, retry/recovery test, out-of-order test, crash-window test, idempotency assertion and observable failure result. Do not claim exactly-once delivery without a precise end-to-end proof.

### Priority 3 — Search and retrieval quality with tenant boundaries

**Why third:** Business-wide search and Sarah's contextual assistance can create high user value, but incorrect retrieval or cross-tenant leakage is unacceptable.

**Study:** [Build Your Own Search Engine](https://github.com/codecrafters-io/build-your-own-x#build-your-own-search-engine), [AI Model / RAG](https://github.com/codecrafters-io/build-your-own-x#build-your-own-ai-model), and [Database](https://github.com/codecrafters-io/build-your-own-x#build-your-own-database).

**Avenize questions:**
- Can search results be traced to authorized source records?
- Are tenant and record-level permissions applied before content reaches an LLM?
- How are stale, deleted or permission-revoked documents removed from retrieval?
- Are relevance, recall and citation/provenance measured against a fixed evaluation set?

**Experiment:** Synthetic multi-tenant corpus with deliberately planted cross-tenant decoys, stale records and prompt-injection strings.

**Evidence:** Retrieval precision/recall on a labeled set, source attribution, deletion/revocation test, cross-tenant negative control and prompt-injection resilience test.

### Priority 4 — HTTP, networking and edge execution

**Why fourth:** The application depends on browser/API/Worker interactions, webhooks and public entry points. Protocol understanding helps distinguish application defects from network, caching and edge behavior.

**Study:** [Build Your Own Web Server](https://github.com/codecrafters-io/build-your-own-x#build-your-own-web-server) and [Network Stack](https://github.com/codecrafters-io/build-your-own-x#build-your-own-network-stack).

**Avenize questions:**
- Are timeouts, body-size limits, retries and error semantics consistent?
- Are webhook signatures, replay protection and request-origin assumptions explicit?
- Are cache keys safe for tenant-specific or authenticated responses?
- Are rate limits and abuse controls verified at the correct boundary?

**Experiment:** Local HTTP server and request fuzzer against synthetic endpoints; no production traffic.

**Evidence:** Protocol conformance, malformed/oversized request tests, timeout behavior, cache isolation and abuse-control negative controls.

### Priority 5 — Container isolation and reproducible verification

**Why fifth:** Avenize needs trustworthy security and database rehearsals even when hosted CI runner allocation is unavailable. Isolated experiments must not leak secrets or mutate production.

**Study:** [Build Your Own Docker](https://github.com/codecrafters-io/build-your-own-x#build-your-own-docker).

**Avenize questions:**
- Are local test environments reproducible and pinned?
- Are containers run without unnecessary privileges, host mounts or secret exposure?
- Are test databases disposable and demonstrably separate from production?
- Can test output be tied to exact commit and environment identity?

**Experiment:** Disposable PostgreSQL and test-runner containers with synthetic fixtures and explicit no-production-network/credential controls.

**Evidence:** Rebuild-from-clean-state proof, container configuration review, secret scan, network boundary test and exact SHA/environment capture.

## 4. Adoption decision rules

For every candidate, choose exactly one:

- **ADOPT:** A measured Avenize gap exists and the approach materially improves it.
- **ADAPT:** The underlying principle is useful, but Avenize's existing architecture is the better host.
- **DEFER:** Potential value exists, but evidence, capacity or prerequisites are missing.
- **REJECT:** No meaningful Avenize problem is solved, or cost/risk exceeds benefit.

A tutorial's implementation is not the default adoption target. Prefer the smallest proven change to Avenize's existing canonical systems.

## 5. Initial status

| Priority | Status | Next proof |
|---|---|---|
| Database | DISCOVERED — not benchmarked | Select one measured query/transaction path and capture baseline |
| Distributed systems | DISCOVERED — not benchmarked | Trace one canonical business event through retry and replay |
| Search/RAG | DISCOVERED — not benchmarked | Build labeled synthetic retrieval set with tenant decoys |
| HTTP/network | DISCOVERED — not benchmarked | Select one Worker/API journey and test protocol/failure behavior |
| Containers | DISCOVERED — not benchmarked | Reproduce one isolated database/security battery from clean state |

**No maturity level is awarded by this map.** It identifies the next measurements required.


## 6. Benchmark repository study

The focused engineering-practice comparison and Avenize adoption decisions are recorded in [Increment 3 — Benchmark Repository Engineering Study](./BUILD_YOUR_OWN_X_BENCHMARK_STUDY.md). This is a source-based study, not a certification of the benchmark projects or an automatic approval to copy their stacks.
