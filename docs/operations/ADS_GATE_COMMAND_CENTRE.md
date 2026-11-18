# Avenize ADS Gate Command Centre

This programme operationalizes the ADS Gate roadmap in a source-controlled, fail-closed register.

## Commands

```bash
node scripts/ads-gate-command-center.mjs report
node scripts/ads-gate-command-center.mjs json
node scripts/ads-gate-command-center.mjs validate
```

The command defaults to `docs/operations/ads-gate-work-packages.json`. An alternate manifest can be supplied with `--manifest=path`.

## Status lifecycle

- `UNVERIFIED`: no accepted implementation evidence has been recorded.
- `IN_PROGRESS`: an owner is actively implementing the package.
- `PASS`: implementation and required evidence have been recorded.
- `FAIL`: a verification check failed.
- `BLOCKED`: an external dependency or authorization prevents completion.
- `ACCEPTED_LIMITATION`: a named risk owner, rationale and expiry are recorded. This does not satisfy a P0/P1 release requirement.

A PASS requires an evidence object containing:

- `commit_sha`: exact tested Git commit; must equal the frozen release candidate.
- `tree_sha`: exact Git tree; must equal the frozen release candidate.
- `command`: reproducible command or verification action.
- `result`: concise observed result.
- `artifact`: path or URL to raw evidence.

The manifest's `release_candidate.commit_sha` and `release_candidate.tree_sha` must be frozen first. Every PASS must match both exact values. Full 40-character hashes are required. Never combine evidence from different candidates.

## Release decision

The CLI returns `ADS GATE YES` only when:

1. Every P0 and P1 work package is PASS.
2. Every QA certification package is PASS.
3. QA-06 owner release authorization is PASS with evidence.

Otherwise the decision is NO-GO. The default manifest deliberately starts UNVERIFIED; it does not inherit old reports or imply that current production state has been checked.

## Payment ordering

QA-05 is final payment lifecycle proof. It must remain unverified or blocked until all preceding requirements are satisfied and the owner explicitly authorizes a controlled transaction. This CLI does not initiate payments, deploy, apply migrations or mutate production.

## Scope separation

In-app advertising and advanced monetization are listed as post-gate work. They become pre-release blockers only if they are part of the advertised launch scope or a required dependency.

## Operational boundaries

This command centre is read-only. It does not alter Git branches, production databases, Cloudflare, billing or payment systems. Changes to status require a reviewed source change and evidence.
