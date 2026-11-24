# Critical Excellence Engine

Read-only, evidence-first engineering screening for Avenize.

## Commands

```bash
npm run excellence:test
npm run excellence:scan
npm run excellence:scan:strict
npm run excellence:guardian
npm run excellence:verify
```

Reports are generated at `reports/critical-excellence/latest.md` and `latest.json`. The scanner includes stable rule IDs, specialist ownership, severity, confidence, exact file/line evidence, redaction for credential-shaped evidence, fingerprints and correlation IDs.

## Specialist registry

See `hunters/registry.json` for the specialist inventory and implementation maturity. Initial static rules cover bug, error, security, secret, database, dependency, performance, regression, accessibility, API, infrastructure, reliability, architecture, data-integrity, threat, test-coverage and code-quality leads. Root-cause analysis groups correlated observations but does not infer causality. Load and UX specialists are registered with integration work pending. Release Guardian screens unresolved Critical/High leads; it does not authorize deployment or certify a release.

## Output contract

`finding.schema.json` defines the machine-readable finding contract. `OPERATING-MODEL.md` defines severity, triage, reproduction, remediation, duplicate correlation and independent verification.

## Safety and limits

- Local source scanning is read-only; generated reports are the only files written.
- No production access, live endpoint probing, migrations, deployment, external advisory lookup, browser automation or load test is performed.
- Credential-shaped evidence is redacted before report output.
- Heuristic matches are leads, not confirmed defects. Validate context and reproduce before remediation.
- A clean scan is not proof of defect absence. Screening clear is not release certification.
