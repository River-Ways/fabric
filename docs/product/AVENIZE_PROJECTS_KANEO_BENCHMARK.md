# Avenize Projects — Kaneo-informed product direction

**Reference classification:** Kaneo is REFERENCE only. Do not transplant its code, schema, backend, authentication, permissions or UI.
**Product owner:** Avenize.
**Canonical data:** Existing Avenize `projects`, `tasks`, staff, time, dependency, event and capacity models.

## Product intent

Projects should help an owner or team lead answer:

- What are we trying to achieve?
- Who owns the outcome?
- What work remains?
- What is blocked or overdue?
- Are we making progress?
- What should happen next?

The experience should remain understandable to a non-technical business owner and work across industries and countries. Industry-specific job pipelines remain specialised workflows, not the universal project data model.

## What we learn from Kaneo

Kaneo's public project describes patterns including board, list, calendar and Gantt views; backlog, filters and search; task descriptions, attachments, subtasks, dependencies, labels, comments and time tracking; workspace membership and roles; custom columns/fields; repository rules; notifications; webhooks, API and MCP.

These are a benchmark checklist, not a commitment to ship every feature at once.

## Existing Avenize foundations to reuse

- `projects`: canonical project record with business ownership, name, description, status, owner and due date.
- `tasks`: canonical work item with `project_id`, assignee, status, priority, due date and estimates.
- `work_dependencies`: dependency relationships and blocked-work visibility.
- Task subtasks and time tracking: existing foundations; verify the complete user journey before claiming parity.
- `project_templates` and `create_project_from_template`: tenant-scoped reusable project patterns and transactional project/task creation.
- `resource_allocations` and `capacity_intelligence`: workload and capacity foundations.
- Business events, audit trail and RLS: existing platform-wide foundations.

Do not create a second project table, task table, time ledger, dependency model or membership system.

## First implementation slice

The current feature branch introduces a unified Projects workspace that:

- Reads canonical projects and their linked tasks for the active business.
- Provides board and list views with search and status filtering.
- Creates projects using the existing `projects` table.
- Adds tasks to the selected project using the existing `tasks` table and `project_id`.
- Updates project/task status with an explicit active-business filter.
- Preserves the existing industry-specific Jobs pipeline at `/app/projects/jobs`.
- Keeps existing project templates available.

This is a source-level implementation slice. It is not yet runtime-certified; typecheck, unit tests, browser tests, RLS validation and a real tenant-scoped journey must pass before release claims.

## Next capability sequence

1. **Project detail completeness:** owner reassignment, editable dates/description, activity history and linked records.
2. **Task execution depth:** subtasks, dependencies, blockers, labels, comments and attachments using existing contracts.
3. **Planning views:** calendar, milestones and Gantt/roadmap using canonical due dates and dependencies.
4. **Workload:** time estimates/actuals, capacity and allocation views, with correct role visibility.
5. **Automation and notifications:** only through existing governed event/workflow systems; no hidden side effects.
6. **Integration surface:** API/webhooks/MCP only after authorization, audit, idempotency and tenant-isolation contracts are verified.

## Non-negotiable product boundaries

- Supabase RLS and server-side authorization remain the security boundary.
- Every query and mutation is scoped to the active business; cross-business negative tests are required.
- Customer-visible Projects is separate from River Ways internal engineering management in Plane.
- Do not expose River Ways platform administration to customer accounts.
- Do not infer that schema or route presence means the workflow works in production.
- Preserve Avenize's global product direction, current brand constitution, accessibility, responsive behavior and plain-language UX.
