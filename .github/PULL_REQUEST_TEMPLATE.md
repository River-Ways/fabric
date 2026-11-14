## Summary
<!-- What changed, why, and the customer/business outcome? -->

## Change classification
- Risk tier: R0 Critical / R1 High / R2 Standard / R3 Low
- Accountable owner:
- Implementing author/agent:
- Independent reviewer (required for R0 and designated R1):
- Issue / work item:
- Base SHA:
- Proposed head SHA:

## Scope and impact
- Affected modules/services:
- Affected customer journeys:
- Affected APIs, database objects, RLS policies, Edge Functions, Workers, jobs or integrations:
- Data classification / privacy impact:
- Security threats and abuse cases:
- Financial / ledger / payroll impact:
- Web/mobile client compatibility:
- Accessibility, localization and performance impact:
- Explicitly out of scope:

## Customer experience protection
- [ ] Existing login, sessions, permissions and workspace context remain safe.
- [ ] Existing records, settings, preferences and unsaved work are preserved.
- [ ] Critical workflows and failure/recovery states remain functional.
- [ ] Supported mobile/web clients and API consumers remain compatible.
- [ ] Loading, empty, offline, timeout and error states are handled.
- [ ] No surprise feature removal or activation; customer communication is planned if needed.

## Data and compatibility
- [ ] Database/API/event changes follow Expand-Migrate-Contract where applicable.
- [ ] Fresh-install and upgrade paths are tested where applicable.
- [ ] Migration repeatability, data invariants and rollback/forward recovery are addressed.
- [ ] Financial records use auditable compensating corrections; no silent ledger edits.
- [ ] Cross-tenant isolation is tested for every affected surface.
- [ ] No migration history rewrite or unapproved expansion of the production migration set.

## Security and privacy
- [ ] Server-side authorization is enforced; UI hiding is not treated as security.
- [ ] Least privilege, secret handling and input/output safety are reviewed.
- [ ] Positive and negative authorization tests cover relevant roles and tenant boundaries.
- [ ] Dependency/supply-chain and data exposure impact are assessed.
- [ ] No production/customer data or secrets are included in test fixtures or artifacts.

## Required evidence
- [ ] Scope is limited to the stated task; unrelated work is excluded.
- [ ] Tests were run against the final proposed commit SHA.
- [ ] Test commands, tool versions and exact PASS/FAIL/BLOCKED/NOT RUN counts are recorded.
- [ ] Relevant negative controls or regression tests prove the old failure would be caught.
- [ ] R0/R1 critical controls have independent review and evidence.
- [ ] Production-sensitive changes include required live verification or are explicitly BLOCKED.
- [ ] Public SEO/discovery changes keep page content, canonical metadata, sitemap, robots, Worker routing and tests aligned.
- [ ] No unsupported product, customer, security, compliance, pricing or performance claims were introduced.
- [ ] No secrets, customer data, generated artifacts, unrelated formatting churn, paid dependencies or spend were added.

## Verification performed
| Gate | Command / environment | Exact SHA | Result (PASS/FAIL/BLOCKED/NOT RUN/UNKNOWN) | Evidence |
|---|---|---|---|---|
| Static/type/lint | | | | |
| Unit/integration/contract | | | | |
| Security/negative controls | | | | |
| Database/migration | | | | |
| Browser/mobile/accessibility | | | | |
| Performance/reliability | | | | |
| Build/artifact | | | | |
| Independent review | | | | |

## Rollout and recovery
- Release method / cohort:
- Feature flag and safe default:
- Pre-release health baseline:
- Success thresholds / observation window:
- Automatic stop conditions:
- Rollback or forward-recovery procedure:
- Data reconciliation / restore procedure:
- Customer communication plan:
- Required production authorization (if any):

## Release status
- [ ] IMPLEMENTED
- [ ] TESTED
- [ ] INDEPENDENTLY REVIEWED
- [ ] APPROVED FOR RELEASE
- [ ] MERGED
- [ ] DEPLOYED
- [ ] PRODUCTION VERIFIED
- [ ] BLOCKED (explain below)

## Remaining risks, exceptions and blockers
<!-- Name each residual risk, owner, compensating control, expiry/review date, and missing evidence. BLOCKED/NOT RUN/UNKNOWN are never PASS. -->
