# Critical Excellence operating model

## Finding lifecycle

`needs-triage -> confirmed -> in-remediation -> fixed-pending-verification -> verified-fixed`

Alternative terminal or exception states: `false-positive`, `accepted-risk`, `reopened`.

A finding is not confirmed because a regex matched. Confirmation requires source-context review and a reproducible test, exploit demonstration in an authorized isolated environment, or other direct evidence. A false-positive decision requires a short rationale.

## Severity

- **CRITICAL** — credible compromise, irreversible data loss, or broad safety impact.
- **HIGH** — material security, integrity, availability or core-workflow impact.
- **MEDIUM** — bounded defect or meaningful degradation with a workaround.
- **LOW** — limited impact, maintainability or hygiene concern.
- **INFO** — observation without an identified defect.

Severity and confidence are separate. A high-severity, low-confidence lead is a triage priority, not a confirmed critical defect.

## Evidence requirements

Every report entry should include stable rule ID, hunter, severity, confidence, exact file and line, minimal evidence, rationale and lifecycle status. Confirmed defects additionally require reproduction steps and expected/actual behaviour. Remediation requires the fixing commit and regression test. Verification requires a separate reviewer or independently executed check.

## Duplicate correlation

Use a stable fingerprint derived from rule ID, normalized path and normalized evidence. Multiple hunters may attach evidence to one issue; do not count duplicate observations as separate defects.

## Safety boundary

All default scans are local and read-only. Network, production, database, load and destructive tests are disabled unless separately authorized and run against explicitly designated non-production targets. Never print secrets into reports; redact credential-shaped values. Do not modify production, run migrations, deploy, merge or push release changes as part of hunting.

## Certification

The engine can produce a screening report. It cannot declare a release certified. Certification requires complete scope, successful relevant tests, closed or explicitly accepted findings, exact commit identity, independent review, and authorized release approval.
