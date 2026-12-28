# Avenize engineering and product workstream register

**Last reconciled:** 2026-12-28
**Repository:** `River-Ways/fabric`
**Rule:** Preserve these workstreams independently. A design task must not displace engineering infrastructure, security, Ads Gate or post-Ads product delivery.

## 1. Engineering intelligence — Addy Osmani Agent Skills

- **Purpose:** Improve how Avenize is planned, coded, debugged, tested, reviewed and delivered.
- **Repository:** [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills)
- **Avenize PR:** [#1147](https://github.com/River-Ways/fabric/pull/1147)
- **Branch:** `engineering/addy-agent-skills-20261227`
- **Candidate SHA:** `6704ee8197af4e15446e1ae665cb281ca15281db`
- **Source state:** Eight upstream skills pinned to an immutable commit; Avenize-native security, interface and delivery skills preserved; Agent Harness passed.
- **Latest check evidence:** Design Constitution, UI/UX Constitution, Anti-Slop, Lint, UX Gate, Schema Drift, Capability Foundation, CodeQL and Dependency Review passed on the recorded candidate. Build and E2E were skipped. Failures remain in strict repository verification (485 lint warnings / zero errors), Edge Function test integrity (remote Deno dependency hash mismatch), production dependency audit (48 total vulnerabilities, including 3 high in production dependencies), Semgrep (79 blocking findings), Gitleaks/TruffleHog, MobSF and ASAL-5. Treat scan findings as unresolved until each is triaged; do not assume false positives or expose secret values.
- **Release state:** Draft / NO-GO. These security, dependency, edge-test and repository-verification failures remain blockers. The Brand Constitution gate passed on this candidate; do not misclassify it as a blocker. Do not weaken security or verification gates to force a green result.
- **Next:** Resolve blockers in their owning workstreams, rerun checks against the exact candidate SHA and obtain independent review. Do not merge solely because the skill harness passed.

## 2. Internal engineering management — Plane

- **Purpose:** Manage River Ways/Avenize engineering backlog, ownership, priorities, blockers, dependencies and delivery state.
- **Reference:** [makeplane/plane](https://github.com/makeplane/plane)
- **Classification:** Internal tool integration, not an Avenize customer feature.
- **Operating contract:** [PLANE_INTERNAL_WORKFLOW.md](./PLANE_INTERNAL_WORKFLOW.md)
- **Current state:** Adoption workflow documented; no Plane workspace, account connection, API integration or self-hosted instance has been verified as operational.
- **Authority:** Plane owns work coordination. GitHub owns code, PRs, CI, commits and exact-SHA evidence. Avenize/Supabase owns customer records and permissions.
- **Next:** Configure a restricted internal workspace, reconcile active Ads Gate work from GitHub (do not bulk-import history), and complete one work item through review → verify → integrate → certify. Do not enable paid infrastructure or expose customer data.

## 3. Customer product — Native Avenize Projects (Kaneo-informed)

- **Purpose:** Give Avenize customers a clear, global project-and-work experience.
- **Reference:** [usekaneo/kaneo](https://github.com/usekaneo/kaneo)
- **Classification:** Reference patterns only; no Kaneo code/schema transplant.
- **Architecture:** [AVENIZE_PROJECTS_KANEO_BENCHMARK.md](../product/AVENIZE_PROJECTS_KANEO_BENCHMARK.md)
- **Implementation PR:** [#1151](https://github.com/River-Ways/fabric/pull/1151)
- **Branch:** `feat/avenize-projects-kaneo-informed-20261227`
- **Latest implementation SHA:** `f3b76dd5995d4c835980826f3f3eb08d64236549` (explicit active-reviewer authorization hardening and matching catalog contract).
- **Implemented slice:** Global Projects board/list, search and status filters, overview counts, project creation/status updates, project detail editing (name, description, owner, due date), task creation/editing, and task status updates. Reuses canonical `projects`, `tasks`, `work_dependencies`, `task_comments`, and `task_time_logs`; Nigeria-specific Jobs remains at `/app/projects/jobs`.
- **Dependency/blocker slice:** Same-project prerequisites, self/duplicate/cycle prevention, blocker display, manual external prerequisite satisfaction, and automatic prerequisite synchronization when a task is completed or reopened.
- **Collaboration and effort slice:** Existing `task_comments` and `task_time_logs` provide discussion and time entries; hours are validated and the existing trigger maintains `tasks.actual_hours`. Latest three comments and time entries are displayed.
- **Task review slice:** Existing review columns from migration 084 are surfaced for approval/rework, reviewer attribution and feedback. New additive migration `20261228000100_project_task_review_rpc.sql` provides a SECURITY DEFINER RPC that requires an authenticated caller and resolves an active reviewer staff row in the task's exact business; it locks the completed task, updates review metadata, returns rejected tasks to in-progress, and reopens dependent blockers atomically. A separate status trigger clears prior review attribution and feedback when approved/completed work is reopened through a status-only change, requiring a fresh review after re-completion; it preserves the new `needs_rework` decision when the review RPC itself reopens a task, including a repeated rework decision by comparing all review metadata fields rather than review_status alone. The RPC refreshes `reviewed_at` with `clock_timestamp()` so repeated decisions remain distinguishable even in one transaction. A BEFORE UPDATE trigger independently checks the active staff role for direct review-field writes. Both guards avoid relying on the shared `has_business_role()` helper's trusted server-session shortcut. No new table or parallel review data model is introduced.
- **Static source contract:** GitHub readback confirms active-business scoping, canonical entities, review RPC use, role enforcement in the migration, reviewer attribution and blocker synchronization. Frontend source-contract tests and a database catalog contract (`tests/database/65_project_task_review_authorization.sql`) assert these behaviors, including that the review RPC and trigger use explicit active-staff checks rather than `has_business_role()`, and that status-only reopening clears stale review metadata without erasing an intentional `needs_rework` decision; neither has been executed. A behavioral lifecycle section has now been added to `tests/database/04_rls_attack_suite.sql`, reusing its isolated two-business fixtures to exercise cross-business review denial, inactive-former-reviewer denial, non-reviewer direct-write denial, approval attribution, reset-on-reopen, first and repeated rework decisions, re-approval after rework, dependent-blocker reopening, and mandatory feedback. This remains authored test coverage, not an executed result.
- **Verification state:** PR #1151 is draft and currently points to `09ef25ea65d85e7d970c6ed62d2cfe632becfcfb`. This commit corrects the frontend source-contract assertions to match the implemented explicit active-staff authorization (`get_current_staff()`) rather than the older `has_business_role()` helper. The previous observed check snapshot was for an earlier head and included failing Cloudflare Workers build checks; no workflow runs were returned for the new exact head at the latest refresh. Vitest, TypeScript, full build, browser journey, RLS negative tests, independent review and production verification remain uncertified. Keep PR #1151 in draft.
- **Next:** Obtain exact-head CI results; execute the Projects source-contract and database catalog/behavioral suites; then complete a two-business tenant-isolation Preview journey and independent review.

## 4. Post-Ads development continuity

Plane should receive active Ads Gate and post-Ads work by reconciling current GitHub PRs and evidence, not by inventing duplicate tickets.

Keep these states distinct:
- implemented;
- reviewed;
- locally verified;
- CI verified;
- integrated;
- certified;
- release ready;
- released and live-verified.

The current Ads Gate candidate and its open remediation PRs remain the evidence source until Plane is operational. A Plane status never authorizes production deployment, migration, DNS change, billing, payment action or customer-data mutation.

## 5. Cross-workstream invariants

- Preserve current Avenize architecture, tenant isolation, RLS and server-side authorization.
- Do not expose River Ways platform administration to customer accounts.
- Keep customer Projects separate from internal engineering management.
- Keep Vercel Free/Hobby; no paid upgrade without explicit approval.
- Do not change production traffic, DNS, production data, payments or secrets as part of these workstreams.
- A source change is not a verified feature; a passing static check is not runtime certification.
- Every closeout must name the exact branch/SHA, checks actually run, independent reviewer, remaining blockers and release boundary.
