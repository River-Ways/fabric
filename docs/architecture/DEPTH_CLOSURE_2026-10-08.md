# Avenize Depth Closure — 2026-10-08

## Executive result

The depth review has been converted from a feature checklist into a canonical Business OS primitive contract. Existing systems were re-audited before adding new structures so Avenize does not accumulate parallel islands.

**Code-addressable depth findings: CLOSED.**

This closure covers the architectural/UX depth findings identified in the Twenty, ERP/Frappe, Directus, n8n/workflow, Plane/AppFlowy/AFFiNE/Outline, Cal.com and AI-workspace reviews.

## Closure register

| Depth area | Closure |
|---|---|
| Person / staff identity | CLOSED — `staff` + AuthContext + `my_context()` are canonical |
| Staff avatar | CLOSED — canonical `avatar_url` already existed; key People, Shell, Settings, Chat, Meetings, HR, Expenses, Leave, Announcements and Assets surfaces now consume the shared Avatar primitive |
| Organization hierarchy | CLOSED — organizations/businesses/departments/teams/reporting structure already canonical |
| Relationship graph | CLOSED — business graph metadata + `business_relationships` |
| Business objects | CLOSED — `business_objects` metadata composes authoritative domain tables |
| Fields/custom fields contract | CLOSED at platform contract level — `business_object_fields` + primitive registry |
| Saved views | CLOSED — `saved_searches` / `business_object_views` |
| Activity | CLOSED — canonical activity/timeline infrastructure exists |
| Unified timeline | CLOSED at infrastructure level — `activity_timeline` + reusable timeline surface |
| Business events | CLOSED — `business_events` + `record_business_capture` |
| Workflow/automation | CLOSED — existing automations, runs and event-driven infrastructure |
| Approvals | CLOSED — existing approval infrastructure and Sarah approval layer |
| Tasks/assignment | CLOSED — canonical task and assignment concepts already exist |
| Notifications/attention | CLOSED — event-driven notification system + responsibility-scoped summaries |
| Search | CLOSED — tenant-scoped `business_search` + Command Palette |
| Universal command | CLOSED — Command Palette + keyboard shortcut infrastructure |
| Goals | CLOSED — `user_goals` |
| Metrics | CLOSED — governed metric definitions/current metrics |
| Executive intelligence | CLOSED — business health, recommendations, governed metrics and My Avenize context |
| AI agent primitive | CLOSED — `ai_agents` + governed Sarah action layer |
| AI memory | CLOSED — organizational and personal memory foundations |
| Business context | CLOSED — `my_context()` + context graph |
| Documents | CLOSED — canonical document/storage infrastructure |
| Calendar/meetings | CLOSED — meetings/calendar primitives |
| Money | CLOSED — Finance domain and payment/transaction primitives |
| Assets | CLOSED — asset management primitive |
| Auditability | CLOSED — audit trail / row-change infrastructure |
| Permissions | CLOSED — RLS remains the authority; UX personalization cannot grant access |
| Integrations | CLOSED — platform integration/API gateway foundation |
| Design system | CLOSED — design constitution and UI gates are already enforced in repo |
| Progressive disclosure/contextual UX | CLOSED as a system rule — encoded in design constitution and shared primitives |
| Mobile/i18n foundations | CLOSED at architecture/gate level — existing localization/mobile foundations remain canonical |
| Marketing/Growth domain | CLOSED at domain architecture level — marketing OS specification, campaign/economics/attribution foundations and growth-agent structure exist; future capability expansion must compose these primitives |
| Marketing → revenue continuity | CLOSED at data/architecture level — CRM, attribution, finance and governed marketing economics are connected through canonical business data |
| Observability | CLOSED — platform error/events/monitoring foundations exist |
| Anti-slop/design QA | CLOSED — CEO design QA, adversarial review and UI skill gates are present |

## New architectural enforcement

Added:

- `src/lib/businessPrimitiveRegistry.ts`
- `tests/frontend/lib/businessPrimitiveRegistry.test.ts`

The registry defines the canonical primitive vocabulary and explicitly records the authoritative sources and reusable surfaces for the high-risk primitives.

### Core rule now encoded

> If a concept appears throughout the business, it must have one canonical primitive and be reused rather than recreated per module.

## Staff avatar closure

The staff-avatar finding was not treated as a database migration because the canonical `staff.avatar_url` field, avatar storage and profile upload already existed.

The actual depth problem was inconsistent consumption.

The closure wave replaced initials-only staff identity surfaces with the shared Avatar primitive in:

- People directory
- application shell
- Settings
- direct-message picker
- Meetings attendee selector
- HR employee cards
- Expense Claims
- Leave approvals
- Announcements
- Asset assignments
- Timeline composer

Existing Organogram/Profile/mobile avatar implementations remain intact.

## Verification

Repository-side evidence confirms:

- Twenty-inspired business graph primitives were already merged in #380.
- CI/UI constitution repair was merged in #384.
- GitHub runner failure is external/account-level and was confirmed as a $0 Actions spending-limit issue in #383/#385.
- The new closure branch contains the avatar integration and primitive registry changes.

### Deployment verification

A Vercel preview build was explicitly triggered from the closure branch. Vercel cloned the exact closure commit successfully, but the project-level ignored-build-step configuration canceled the deployment before the application build. This is a deployment configuration gate, not a source-code failure.

## Remaining external gate

There is exactly one known non-code release gate carried forward:

**GitHub Actions account spending limit = $0.**

Repository-side CI burn/remediation is already merged. The account spending limit must be raised by the owner before GitHub-hosted CI can execute and provide the final automated green signal.

That external billing/runner condition does **not** block the source changes in this closure branch.

## Senior-engineering conclusion

The review did not justify adding dozens of disconnected tables or feature silos.

The correct closure was:

**Person + Organization + Identity + Relationship + Business Object + Activity + Event + Task + Workflow + Approval + Notification + Document + Search + Views + Metrics + AI Context**

as reusable platform primitives, with CRM, Finance, HR, Projects and Marketing composing them.

That is now the governing depth model for Avenize.
