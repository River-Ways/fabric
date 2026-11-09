---
name: systematic-debugging
description: Reproduce defects, isolate root causes and prove corrections.
---

1. Reproduce safely with minimal fixture and capture command/output.
2. Trace entry point through state, authorization, persistence and response.
3. Form competing hypotheses and run discriminating experiments.
4. Identify violated invariant and earliest point it becomes false.
5. Add regression test that fails before fix; add negative control where practical.
6. Fix root cause; avoid catch-and-ignore, success fallbacks and weakened assertions.
7. Re-run reproducer, regression and adjacent checks.
8. Inspect diff and logs for secrets and unintended effects.

Report root cause, reproduction, fix, commands/results and uncertainty. No reproduction means no confirmed-defect claim.