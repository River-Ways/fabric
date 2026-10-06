---
name: closeout-management
description: Manage Avenize work as an evidence-based production closeout.
---

# Closeout Management

For every task:

1. State the user/business outcome.
2. Inspect the current repo and production evidence.
3. Identify the smallest safe implementation.
4. Implement it.
5. Run the narrowest relevant tests first, then broader gates.
6. Run an adversarial review for meaningful changes.
7. Verify deployed behavior when the change is production-facing.
8. Perform a legacy-zero sweep on affected UI surfaces.
9. Record evidence, remaining risks, and human-only actions.
10. Keep the task open if acceptance criteria are not met.

## Quality principle

Optimize for outcome, not activity. A task is closed only when the user-visible result is correct, coherent, verified and supported by evidence.
