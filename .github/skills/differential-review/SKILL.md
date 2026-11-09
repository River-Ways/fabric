---
name: differential-review
description: Review exact base-to-head changes for regressions and unintended scope.
---

Establish exact base/head SHAs; inspect full diff, changed files and callers. Do not conflate branches or trust stale refs. For each behavior record prior/new behavior, invariant, affected roles/tenants, compatibility and tests. Search sibling implementations for variant defects. Inspect deletions and configuration changes. Flag unrelated edits, generated drift, weakened checks, secrets, public API changes and migration hazards. Verify intended base and ancestry.