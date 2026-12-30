# Foundry Feature Work Item

> Copy this file into the work item's planning record. Keep one authoritative record per feature, upgrade, defect, or engineering experiment.

## Identity and accountability

- **Work item ID:** `FND-___`
- **Title:**
- **Owner:**
- **Priority:** P0 / P1 / P2 / P3
- **State:** PROPOSED
- **Related Avenize module(s):**
- **Branch / PR:**
- **Candidate commit:**

## User and business outcome

**Who experiences the problem or benefit?**

**Current behavior / evidence:**

**Desired outcome:**

**Why this matters now:**

## Scope and acceptance

### In scope
-

### Explicitly out of scope
-

### Acceptance criteria
- [ ] Observable user/business outcome is achieved.
- [ ] Existing supported behavior remains compatible unless an explicit product decision changes it.
- [ ] Failure, empty, loading, permission-denied, and recovery states are covered where applicable.
- [ ] Relevant accessibility, responsive, localization, and performance expectations are met.

## Impact and dependency map

List only surfaces actually affected; identify the owner/contract for each.

| Surface | Existing behavior / contract | Proposed impact | Validation |
|---|---|---|---|
| Routes / navigation | | | |
| UI / components | | | |
| Database / migrations | | | |
| RLS / authorization / roles | | | |
| RPC / API / edge functions | | | |
| Events / jobs / notifications | | | |
| Entitlements / billing / payments | | | |
| External providers | | | |
| Analytics / observability | | | |
| Mobile / PWA | | | |

## Risk classification

- **Customer/data impact:** None / Read / Write / Delete
- **Security/authorization impact:** None / Low / High
- **Payment/financial impact:** None / Yes
- **External side effects:** None / Email / Webhook / Provider / Other
- **Migration/irreversibility risk:** Low / Medium / High
- **Production release required:** No / Yes

Describe the threat, failure modes, and blast radius:

## Environment and data plan

- **Local:** 
- **Automated test:** 
- **Preview/staging:** 
- **Production:** Not used until separately approved.

Confirm:
- [ ] Synthetic or sanitised test data only.
- [ ] Preview credentials point to the dedicated non-production backend.
- [ ] No service-role or provider secret is exposed to browser code, PR previews, logs, or source control.
- [ ] Reusable test/customer accounts are not mutated or deleted.
- [ ] Disposable test resources have scoped cleanup and verified ownership.

## Construction plan

1.
2.
3.

## Test and proof plan

| Risk / requirement | Test type and command | Positive case | Negative control / regression | Result / evidence |
|---|---|---|---|---|
| Business behavior | | | | |
| Authorization / tenant boundary | | | | |
| Data / migration | | | | |
| Integration / compatibility | | | | |
| Browser / accessibility | | | | |
| Performance / resilience | | | | |

Run only the checks appropriate to the affected surfaces, but explain any omitted high-risk check.

## Integration and recovery

- **Integration target:**
- **Required dependent work:**
- **Feature flag / safe default (if applicable):**
- **Backward compatibility:**
- **Rollback or forward-recovery plan:**
- **Monitoring / alert / owner:**

## Evidence and state transitions

Record exact commit SHA, command, environment, timestamp, result, and durable output for each transition.

| State | Evidence | Date / reviewer |
|---|---|---|
| PROPOSED | | |
| DESIGNED | | |
| CONSTRUCTING | | |
| IMPLEMENTED | | |
| TESTED | | |
| INDEPENDENTLY VALIDATED | | |
| INTEGRATED | | |
| CERTIFIED | | |
| RELEASED | | |
| MONITORED | | |

Never mark a state complete based on an earlier commit. A missing result is BLOCKED / NOT RUN, not PASS.

## Open blockers and decisions

| Blocker / decision | Owner | Required action | Due / dependency | Status |
|---|---|---|---|---|
| | | | | |

## Closure criteria

- [ ] Acceptance criteria evidenced.
- [ ] Required exact-head checks pass.
- [ ] Independent validation completed for material/high-risk changes.
- [ ] No unresolved critical/high-risk blocker.
- [ ] Integration and certification records complete.
- [ ] Release explicitly approved where required.
- [ ] Post-release monitoring reviewed.

**Closure decision:** OPEN / BLOCKED / CLOSED

**Closure evidence:**
