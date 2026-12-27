# Avenize Complete Engineering Standard Implementation Plan

> **For agentic workers:** Execute on the existing isolated PR #1140 branch. Use the design at `docs/superpowers/specs/2026-12-27-avenize-complete-engineering-standard-design.md`.

**Goal:** Establish ACES-001 as an integrated, traceable and CI-enforced engineering operating standard without duplicating existing technical gates.

**Architecture:** Add the human-readable standard, machine-readable policy contract, work-item template and a dependency-free Node validator with focused tests. Wire the validator into the existing CI as a required build dependency.

**Tech Stack:** Markdown, JSON, Node.js built-ins, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-27-avenize-complete-engineering-standard-design.md`

## Global Constraints

- AMDCB-001 remains the business destination authority.
- ACE-001 remains the orchestration discipline.
- Mouse → Maize → Cheese remains the execution method.
- Do not duplicate or weaken existing domain gates.
- No production, DNS, payment, customer-data or secret operations.
- No added package dependencies or paid services.

## Review Focus

- A missing or duplicated discipline must fail the policy gate.
- A changed lifecycle order must fail the policy gate.
- Evidence missing its required SHA for CI/Preview must be rejected.
- BLOCKED or NOT RUN must never be treated as PASS.
- The gate must clearly disclaim product/production certification.

---

### Task 1: Establish the engineering constitution and work-item contract

**Files:**
- Create: `docs/engineering/AVENIZE_COMPLETE_ENGINEERING_STANDARD.md`
- Create: `docs/engineering/engineering-standard.contract.json`
- Create: `docs/engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md`
- Create: `docs/superpowers/specs/2026-12-27-avenize-complete-engineering-standard-design.md`
- Modify: `AGENTS.md`

- [ ] Document the authority hierarchy and all integrated disciplines.
- [ ] Define lifecycle, evidence, risk and approval boundaries.
- [ ] Define a reusable work-item record.
- [ ] Make ACES-001 mandatory in repository agent instructions.
- [ ] Verify all mandatory discipline IDs and control fields in the contract.

### Task 2: Add a testable policy validator

**Files:**
- Create: `scripts/engineering-standard-gate.mjs`
- Create: `scripts/test-engineering-standard-gate.mjs`
- Modify: `AGENTS.md` (validator confirms the mandatory policy is present)

**Interfaces:**
- `validateContract(contract, standardDoc) -> string[]`
- `validateEvidenceRecord(record) -> string[]`
- `isAllowedTransition(current, next) -> boolean`

- [ ] Add tests for valid contract, missing/duplicate disciplines, lifecycle drift, evidence completeness, exact-SHA rules and state progression.
- [ ] Run tests and confirm each negative case is rejected.
- [ ] Implement the smallest validator satisfying those tests.
- [ ] Run the validator against the checked-in contract and standard.

### Task 3: Integrate policy validation into repository CI

**Files:**
- Modify: `package.json`
- Modify: `.github/workflows/ci.yml`

- [ ] Add explicit npm scripts for policy validation and its tests.
- [ ] Add a read-only CI job that runs both commands.
- [ ] Make the build job depend on the policy job.
- [ ] Preserve all existing CI jobs and permissions.

### Task 4: Reconcile the master closure blueprint

**Files:**
- Modify: `docs/closure/AVENIZE_MASTER_DESTINATION_CLOSURE_BLUEPRINT.md`

- [ ] Add ACES-001 authority and relationship cross-reference.
- [ ] Keep the existing destination, requirement register and release boundaries intact.

### Task 5: Verify and review

- [ ] Run policy tests and policy validator.
- [ ] Parse JSON and check JavaScript syntax.
- [ ] Inspect the complete diff and compare all requirements with the design.
- [ ] Inspect the exact-commit GitHub Actions results.
- [ ] Request independent review before merge.
- [ ] Report any remaining limitations without claiming product certification.
