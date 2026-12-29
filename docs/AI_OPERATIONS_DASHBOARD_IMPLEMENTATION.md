# Avenize AI Operations Dashboard — Implementation Workfile

**Date:** 2026-12-29  
**Branch:** `feat/avenize-ai-operations-dashboard`  
**Base:** `ee853666ec98fde08273db0f83dad35f6829b227`  
**Status:** UI implementation started; verification and control-plane work remain open.  
**Product boundary:** This is an Avenize surface inside the existing application, not a separate Operly clone or a new workflow engine.

## Product outcome

Give an authorized business member one operational view of Avenize's existing AI agents, workflow execution, Sarah action runs, activity and human approval checkpoints. Keep automation moving while making high-impact decisions explicit and auditable.

## Existing capability map

| Dashboard capability | Existing Avenize source | Implementation rule |
|---|---|---|
| Agent roster / active state | `ai_agents` | Read within the authenticated member's business; do not create a second agent registry. |
| Workflow execution history | `automation_runs` joined to `automations` | Scope through the parent automation's `business_id`; do not assume the run table itself has a tenant column. |
| Sarah live runs | `sarah_action_runs` | Use existing statuses: requested, awaiting_approval, approved, executing, verified, failed, rejected, expired. |
| AI action approval | `sarah_action_approvals` + `approve_sarah_action` / `reject_sarah_action` | Use existing server-side RPCs; preserve requester/approver separation, risk-role rules, expiry and audit updates. |
| Business approvals | `approval_requests` compatibility view | Keep decisions in the existing approval workflow; link to the existing Approvals page. |
| Agent observations | `ai_agent_logs` joined to `ai_agents` | Preserve claim type and human-reviewed status. |
| Connected apps | Per-business connection registry not yet confirmed | Do not count platform-level integrations as customer-connected apps. |
| Time saved | No attributable time-saved telemetry confirmed | Do not display an estimate as a measured KPI. |
| Global pause / kill switch | No verified owner/admin-only RPC confirmed | Keep the control visibly locked until a server-enforced, tenant-scoped, auditable endpoint and negative tests exist. Never use client-only role checks as authorization. |

## Layout normalization

Use the existing Avenize shell and design tokens; do not copy Operly's shell dimensions over the product's existing navigation.

- Existing Avenize desktop sidebar: 240px (`w-60`), not 248px.
- Existing desktop top header: 56px (`h-14`), not 52px.
- Existing workspace main padding: 24px (`md:p-6`).
- At a 1440px viewport, the remaining workspace is 1200px; after 24px left/right padding, the dashboard content width is 1152px.
- Dashboard header band: minimum 98px within the workspace, below the existing 56px shell header.
- Two-column content: 656px primary + 16px gutter + 480px secondary = 1152px.
- The original 656px + 536px + 16px pairing is 1208px and does not fit either a 1192px or 1152px content area.
- Cards stack at tablet/mobile breakpoints; the approval queue spans the full dashboard content width.

## Source changes started

- `src/pages/AgentOperations.tsx`: new tenant-scoped operational dashboard.
- `src/App.tsx`: lazy route `/app/ai-operations`, protected by the existing intelligence module gate.
- `src/components/Shell.tsx`: AI Operations navigation entry and route-module mapping.
- Uses existing agent, automation, Sarah action, approval and agent-log sources.
- Approval actions use the existing `approve_sarah_action` / `reject_sarah_action` server RPCs with explicit confirmation.
- Query failures are displayed as unavailable, not silently converted into zero.
- No demo data, fake connected-app count or invented time-saved metric.

## Acceptance criteria

1. Route is authenticated and gated by existing module access; no public or platform-admin bypass.
2. Every query is scoped to the active business, including child-table joins through the tenant-owned parent.
3. A tenant-A session cannot see tenant-B agents, runs, logs or approvals even when a different business ID is supplied.
4. AI action approvals call only the existing server-side approval RPCs; server-enforced requester/approver separation, risk-role checks and expiry remain authoritative.
5. Approval state changes only after the server confirms success; errors remain visible and refresh state is read back.
6. Empty, loading, partial-error and unavailable states are distinct from a true zero.
7. No time-saved or connected-app KPI is shown without a measured, attributable source.
8. Global pause remains unavailable until an owner/admin-only server command, audit event and adversarial authorization tests are implemented.
9. Keyboard access, focus visibility, readable status text and mobile stacking pass accessibility/UX checks.
10. Typecheck, lint, unit tests, production build and authenticated tenant-scope browser checks pass on the exact PR head before certification.

## Ordered remaining work

| Priority | Work | Status |
|---|---|---|
| P0 | Verify exact-head typecheck/build and query contracts | Not run |
| P0 | Add tenant-isolation and role/risk/expiry tests for AI approval surface | Not run |
| P0 | Implement server-enforced global pause/resume with audit and negative tests | Blocked pending migration/schema-contract review |
| P1 | Verify per-business connected-app schema and health semantics | Not yet mapped |
| P1 | Define attributable time-saved event model and calculation | Not yet implemented |
| P1 | Responsive, keyboard and screen-reader QA | Not run |
| P1 | Independent review and Preview validation | Not run |

**Evidence rule:** Source presence is implementation evidence only. Do not mark verified, certified or released until exact-head checks and runtime evidence are recorded.
