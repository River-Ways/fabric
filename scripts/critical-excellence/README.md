# Critical Excellence Engine

Avenize's read-only, evidence-first engineering quality scanner.

## Run

```bash
npm run excellence:scan
```

Outputs:
- `reports/critical-excellence/latest.md` — human-readable report
- `reports/critical-excellence/latest.json` — machine-readable findings

Use `npm run excellence:scan:strict` to return a failing exit code when Critical or High heuristic findings exist.

## Initial specialist hunters

The first engine exposes a shared finding contract and focused rule ownership:
- `bughunter` — correctness and logic-risk patterns
- `error-hunter` — exception and observability patterns
- `security-hunter` — dangerous execution and injection sinks
- `secret-hunter` — credential-shaped values
- `code-quality-hunter` — unfinished work and suppressed diagnostics

Next integrations should add dedicated dependency, database, performance, accessibility, API, regression and infrastructure analyzers. They must emit the same finding schema.

## Finding contract

Each finding includes a stable rule ID, hunter, severity, category, confidence, title, path, line, short evidence, rationale and triage status.

## Safety and evidence

- Scans tracked and untracked non-ignored source files; does not change source code.
- No production access, network probes, migrations, deployments or secret transmission.
- Pattern matches are leads, not proof. Validate each finding before remediation.
- Reports contain source-line evidence. Review them before sharing externally.
- Do not mark a release certified from this scanner alone.
