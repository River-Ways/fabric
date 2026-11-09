---
name: test-driven-development
description: Use failing regression tests to drive minimal behavior changes.
---

Translate requirements into observable examples and edge cases. Write the smallest test and confirm it fails for the expected reason. Implement the minimum fix and confirm it passes. Add boundary, error, authorization and concurrency cases proportional to risk. Keep fixtures isolated and deterministic. For security fixes include denied-path and cross-tenant assertions. For data journeys prove sensitivity with a negative control where feasible. Run relevant suites and report exact commands/results; never present skipped tests as passing.