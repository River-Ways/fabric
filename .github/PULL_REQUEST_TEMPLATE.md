## Summary
<!-- What changed and why? -->

## Required evidence
- [ ] Scope is limited to the stated task; unrelated work is excluded.
- [ ] Tests were run against the final commit being proposed (not only an earlier branch state).
- [ ] Test commands and exact PASS/FAIL/BLOCKED counts are recorded below.
- [ ] Relevant negative controls or regression tests prove the old failure would be caught.
- [ ] Production-sensitive changes include the live verification needed, or are explicitly marked BLOCKED.
- [ ] Public SEO/discovery changes keep page content, canonical metadata, sitemap, robots, static Worker routing, and tests aligned.
- [ ] No unsupported product, customer, security, compliance, pricing, or performance claims were introduced.
- [ ] No secrets, user data, generated artifacts, unrelated formatting churn, or paid dependencies/spend were added.

## Foundry engineering gates
- [ ] Work item has an ID, owner, user/business outcome, acceptance criteria, and affected-surface map.
- [ ] Change is isolated to the intended branch/workspace; unrelated work and existing branches/PRs are preserved.
- [ ] Development and Preview use non-production data and credentials; no production customer data is copied into test environments.
- [ ] Database changes are additive/forward-compatible where possible; no applied migration history is rewritten or replayed blindly.
- [ ] Authorization, tenant isolation, and server-side enforcement are tested where relevant, including negative controls.
- [ ] Compatibility is checked across affected routes, modules, APIs/RPCs, schemas, events, entitlements, and external integrations.
- [ ] Rollback or safe forward-recovery plan is documented for changes with operational or data impact.
- [ ] Status labels distinguish IMPLEMENTED, TESTED, INDEPENDENTLY VALIDATED, INTEGRATED, CERTIFIED, RELEASED, and MONITORED.
- [ ] Final evidence is tied to the exact proposed head commit; missing checks are marked BLOCKED, not inferred as passing.
- [ ] Production deployment, customer-data mutation, payments, secrets, DNS/domain, traffic, and paid infrastructure changes remain separately authorised.

## Verification performed
| Check | Command / environment | Result | Evidence |
|---|---|---|---|
| | | | |

## Release status
- [ ] IMPLEMENTED
- [ ] TESTED
- [ ] MERGED
- [ ] DEPLOYED
- [ ] PRODUCTION VERIFIED
- [ ] BLOCKED (explain below)

## Remaining risks / blockers
<!-- State what was not verified. Never infer production success from a local build or green unit tests. -->
