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
- **Latest implementation SHA:** `1547faffd27c6ba566e4c644d9f0f15df376a388` (comments/time-log contract commit; implementation commits `644af458a24e63b86edec9df42ca1ef2be1eb529` and `9b91c692e6fff53b75f2c733b4ecb1e2110f1e13`).
- **Implemented slice:** Global Projects board/list, search and status filters, overview counts, project creation/status updates, project detail editing (name, description, owner, due date), task creation (description, assignee, due date, priority), task status updates, and task detail editing (title, description, assignee, due date, priority). Reuses canonical `projects`, `tasks`, `work_dependencies`, `task_comments`, and `task_time_logs`; existing Nigeria-specific Jobs pipeline remains at `/app/projects/jobs`.
- **Dependency/blocker slice:** Loads task-to-task dependencies for the active business; supports adding same-project prerequisites, rejects self/duplicate/cyclic edges client-side, displays blockers, and updates prerequisite satisfaction when a prerequisite task is completed or reopened. Manual satisfaction acknowledgement is available for externally satisfied prerequisites. Writes filter by active business and task/dependency identity; database RLS remains authoritative.
- **Static source contract:** GitHub readback confirms dependency reads, inserts, scoped satisfaction updates, cycle guard and task-status synchronization. Contract tests now assert these behaviors but have not been executed.
- **Collaboration and effort slice:** Task discussion reads/writes existing `task_comments`; manual time entries read/write existing `task_time_logs`. Both writes include active business and current staff identity. Hours are validated client-side and the existing database trigger maintains `tasks.actual_hours`. Latest three comments and time entries are surfaced per task. No new tables or migration added.
- **Static source contract:** GitHub readback confirms tenant-scoped reads/writes for dependencies, comments and time logs, plus cycle prevention and prerequisite-status synchronization. Contract tests assert these behaviors but have not been executed.
- **Verification state:** Exact-head CI status must be refreshed after this implementation. Vitest, TypeScript, full build, browser journey, RLS negative tests, independent review and production verification remain uncertified. See PR #1151 for current exact-head check details.
- **Next:** Independently review dependency graph semantics and RLS, run exact-head CI and a real tenant-scoped preview journey, then reuse existing `task_comments` and `task_time_logs` for collaboration and effort tracking.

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
