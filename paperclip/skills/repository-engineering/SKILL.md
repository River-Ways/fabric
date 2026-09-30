---
name: repository-engineering
description: Safe implementation workflow for the Avenize repository.
---

# Repository Engineering

- Inspect existing conventions before adding code.
- Reuse existing primitives and services.
- Keep migrations ordered and idempotent.
- Preserve RLS and tenant isolation.
- Prefer small commits and reversible changes.
- Add regression tests for repaired behavior.
- Do not introduce a second source of truth for existing business logic.
