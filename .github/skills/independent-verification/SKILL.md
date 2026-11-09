---
name: independent-verification
description: Challenge claims with reproducible tests, negative controls and exact-commit evidence.
---

Verifier must not be author. Start from exact candidate SHA and isolated checkout where possible. Independently read acceptance criteria. Reproduce original defect or inspect original path; run regression and negative control. Run adjacent suites and inspect raw exit codes/artifacts. For security test positive/negative authorization. For migrations use fresh supported DB versions and repeat application. For generated files compare byte-for-byte. Separate local, CI, staging and production evidence. Verdict PASS/FAIL/BLOCKED/NOT VERIFIED with limitations.