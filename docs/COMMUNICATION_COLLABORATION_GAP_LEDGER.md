# Communication & Collaboration Gap Ledger

**Status:** Source-evidence ledger; not a production certification.
**Workstream:** all-user coverage (PR #479 / Issue #480), Phase A–J of the
communication and cross-team collaboration mandate.
**Evidence rule:** a table, route, migration or component proves only that the
artifact exists. A capability is *verified* only with repeatable authorization +
persistence + lifecycle + regression evidence. No live production claim is made.

Companion domain docs: `docs/domains/COMMUNICATION_AND_COLLABORATION.md`,
`docs/domains/STAFF_RELATIONSHIPS_AND_ORG_STRUCTURE.md`.

## Status vocabulary

- **CONFIRMED DEFECT — FIXED & TESTED** — defect visible in source, fixed, with a
  regression test whose negative control was proven.
- **CONFIRMED DEFECT — OPEN** — directly visible in source; not yet fixed.
- **CONFIRMED MISSING** — the capability does not exist in the repository.
- **FRAGMENTED — CANONICAL SOURCE UNRESOLVED** — parallel implementations exist;
  pick the canonical one before building.
- **SECURITY-SENSITIVE — UNVERIFIED** — source suggests exposure; live
  confirmation pending.
- **FOUNDATION EXISTS — JOURNEY UNVERIFIED** — canonical entities/UI exist; the
  end-to-end journey is unproven.
- **BLOCKED** — needs live credentials or production access.

## Inventory counts (deduplicated, from the live schema)

- Messaging/comment tables: **17** (`messages`, `channels`, `channel_members`,
  `message_reactions`, `chat_conversations`, `chat_messages`, `comments`,
  `comment_attachments`, `task_comments`, `ticket_comments`, `portal_comments`,
  `home_block_comments`, `kb_page_comments`, `meeting_chat_messages`,
  `copilot_messages`, `sms_messages`, `whatsapp_messages`).
- Parallel conversation stacks: **3** (`005_chat`, `046_chat_*`, domain comments).
- Org tables: **4** (`staff`, `departments`, `teams`, `reporting_structure`);
  `team_members` absent.
- Handoff/approval/escalation tables: `handoffs`, `escalation_paths`,
  `escalation_rules`, `operational_intelligence_escalations`.

## Findings

| ID | Capability / affected users | Evidence and status | Risk / required work | Acceptance evidence | Priority |
|---|---|---|---|---|---|
| HD-01 | Cross-department handoffs; all roles | **CONFIRMED DEFECT — FIXED & TESTED.** `handoffs` (066, repaired 080) had membership-only policies: `handoffs_viewable` SELECT and `handoffs_managing` **FOR ALL** both gated only on `business_id IN (SELECT business_id FROM get_current_staff())`. Measured pre-fix as a plain `staff` member: SELECT 1, UPDATE status 1, INSERT 1, DELETE 1 on a handoff they were not part of. | Fixed by `zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql`: read = membership; write = dispatch role (owner/admin/manager/team_lead) **or** row participant; delete = dispatch role only; status lifecycle guarded; `accepted_at` stamped on accept. Reuses `has_business_role`/`get_current_staff`. | `tests/database/27_handoff_authorization.sql` — 9 assertions incl. non-participant deny, participant allow, manager dispatch, cross-tenant read deny, illegal-transition reject. Negative control (reverting to membership-only) fails with exit 3. | P0 |
| HD-02 | Handoff lifecycle state model | **FOUNDATION EXISTS — JOURNEY UNVERIFIED.** `handoffs.status` ∈ `handed_off/accepted/declined/completed` with `accepted_at`, `deadline`, `next_action`, `depends_on`, `evidence`. Transitions were previously unconstrained. | Transitions now guarded (HD-01). Still open: no overdue computation, no escalation on decline, no return-reason field, no UI. | Overdue/declined/returned/unavailable-recipient/duplicate-submission fixtures. | P1 |
| HD-03 | Handoff surface in the product | **CONFIRMED MISSING.** `grep from('handoffs')` → **0** client references and no Edge Function. The table, policies and (now) authorization exist, but no user can create, accept or complete a handoff. | Build the surface on the existing table — do **not** create a second handoff model. Wire notifications on dispatch/accept/decline. | A user can dispatch, receive, accept, decline and complete; state survives reload; unauthorized transitions are refused. | P1 |
| COL-01 | Colleague discovery; all roles | **FOUNDATION EXISTS — JOURNEY UNVERIFIED.** `People.tsx` lists `staff` and filters in-browser on `name/email/department`. `Organogram.tsx`, `Organization.tsx`, `StaffProfile.tsx` exist. | Server-side searchable projection is needed (name, job_title, department) that excludes private fields; browser-side filtering over `select('*')` does not scale and over-exposes. | Search by name/title/department returns only directory fields; unauthorized users cannot read private columns. | P1 |
| COL-02 | Reporting lines and escalation paths | **CONFIRMED MISSING (disconnected).** `reporting_structure (staff_id, manager_id, ...)` exists with RLS but has **0** client references. `staff` has no `manager_id`. `departments.manager_id`/`head_id` and `teams.lead_id` exist. | Choose `reporting_structure` as canonical and surface it, or add `staff.manager_id`. Do not infer manager authority from `role`. | A user can see their manager and escalation path; changing a reporting line updates it; manager authority is explicit, not role-inferred. | P1 |
| COL-03 | Staff directory confidentiality; all members | **CLOSED — FIXED AND TESTED.** `staff_member_read` is row-level only, so `authenticated` column SELECT on every staff column was the exposure. Migration `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` replaces the table-wide SELECT with an explicit per-column grant covering all columns except `date_of_birth` and `emergency_contact`, and adds two SECURITY DEFINER RPCs: `staff_visible_birthdays()` (month/day only, tenant-scoped, for the Company Wall) and `staff_hr_sensitive(staff_id)` (full values for self and owner/admin). Frontend switched to `STAFF_DIRECTORY_COLUMNS` and the RPCs; `phone` deliberately remains directory-readable. Regression test `tests/database/31_staff_directory_privacy.sql` (13 assertions, wired into `verify-local-ci.sh`). Negative control: restoring the table-wide grant fails GROUP 1. | Column-level least privilege plus role-scoped RPCs; no private field on the readable row. | Negative control confirmed: a plain member cannot read another member's `date_of_birth`/`emergency_contact` (column read refused); self and owner/admin can; birthday projection never returns a year. | P1 |
| COL-04 | Team membership | **CONFIRMED MISSING.** No `team_members` table; `teams` has only `lead_id`/`department_id`. | Add a membership join table if teams must drive routing, notifications or scope. Decide before building team views. | Members can be added/removed from a team; team-scoped work and notifications follow. | P1 |
| COL-05 | Org-structure data integrity | **CLOSED — FIXED AND TESTED.** `departments` carried duplicate pairs `parent_department_id`/`parent_id` and `head_staff_id`/`head_id`, plus a separate `manager_id`. 0 divergent rows, so the defect was latent — but two representations of one fact let writers disagree, and the frontend reads the SHORT name (`head_id` in Organization.tsx and Departments.tsx) while the descriptive name is canonical. | Migration `zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql`: a `BEFORE INSERT/UPDATE` trigger makes each pair agree on every write whichever side the writer set, with the descriptive canonical name winning a conflict and a `NOTICE` recording the override so a mismatch is visible rather than silent; existing divergent rows are repaired; a `DO` block self-asserts none remain. Columns are NOT dropped — retiring a column needs the production data and a reviewed migration, and the ledger's own criterion is narrower ("no divergent rows and a single writer path"). `manager_id` is left alone: it is a distinct concept (line manager) that the schema keeps separately from the department head. | `tests/database/37_departments_duplicate_column_guard.sql` (8 assertions, wired into `verify-local-ci.sh`). Negative control: dropping `sync_department_duplicate_columns_trg` fails GROUP 1 (exit 3). | P2 |
| MSG-01 | Canonical conversation model | **FRAGMENTED — CANONICAL SOURCE UNRESOLVED.** Three stacks in use: `005_chat` (channels), `046_chat_*` (customer live-chat), domain comment tables. | Decide the canonical conversation model before extending messaging. Do not add a fourth. | One documented model; the others mapped or retired. | P1 |
| MSG-02 | Message retention and offboarding | **CONFIRMED MISSING.** No retention policy in source; membership-removal behaviour for history, attachments and search is undefined. | Define before implementing: what a removed member retains, what offboarding revokes, how removed content leaves search/notifications/attachments. | Offboarded member cannot reach history, attachments or search results; removed content is absent from all rails. | P0/P1 |
| MSG-03 | Instruction acknowledgement | **CONFIRMED MISSING.** No state distinguishes delivered vs read vs acknowledged. `channel_reads` records reads only. | Model acknowledgement explicitly where genuinely required; do not equate delivery with acknowledgement. | Acknowledged instruction records who acknowledged and when; delivery alone does not. | P2 |
| MSG-04 | Channel messaging feature; all roles | **CONFIRMED DEFECT — FIXED & TESTED.** `channels` SELECT "Channel members can view channels" read `channel_members`; `channel_members` SELECT "Channel members visible" read `channels`. Selecting either as `authenticated` raised *"infinite recursion detected in policy for relation channels"*; `messages` SELECT reads `channel_members`, so it recursed too. The channel feature was unusable. | Fixed by `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql`: one SECURITY DEFINER rule `can_access_channel()` replaces every policy that read another RLS table, so no cycle can form. | `tests/database/28_channel_messaging_authorization.sql` GROUP 1 asserts reads succeed. Negative control (pre-fix policies) raises the recursion error, exit 3. | P0 |
| MSG-05 | Private/direct channel confidentiality | **CONFIRMED DEFECT — FIXED & TESTED.** `channels.type ∈ public/private/direct` and `is_private` exist, but three membership-only SELECT policies were OR'd with the public rule, so any business member could read private and direct channels, their membership rows and their messages. | Fixed by the same migration: public channels stay business-wide; private/direct become membership-only. | Test 28 GROUPs 2–4: a member sees the public channel, sees no non-public channel, cannot read private-channel messages or membership, and a second business sees nothing. | P0 |
| MSG-06 | Message authorship | **CONFIRMED DEFECT — FIXED & TESTED.** `messages` INSERT checked only `sender_id = auth.uid()'s staff` with no channel check, so a user could post into any channel id, in any business. | Fixed: INSERT requires access to the channel **and** authorship as yourself. | Test 28 GROUP 5: posting to an accessible channel succeeds; posting into a private channel and posting as another staff member are both denied. | P0 |
| MSG-07 | Message deletion | **CONFIRMED DEFECT — FIXED & TESTED.** `messages` had **no DELETE policy**, so `Chat.tsx`'s `delete()` silently affected 0 rows. | Fixed: delete your own message, or as owner/admin/manager of the channel's business. | Test 28 GROUP 6: own-message delete allowed; another member's message denied. | P1 |
| MSG-08 | Reaction integrity | **CONFIRMED DEFECT — FIXED & TESTED.** `message_reactions` INSERT checked only `staff_id = auth.uid()'s staff`, with no check that the reactor can see the message's channel. | Fixed: reaction requires access to the message's channel. | Test 28 GROUP 7: reacting to a message in an inaccessible channel is denied. | P2 |
| LC-01 | Customer live chat; support roles | **CONFIRMED DEFECT — FIXED & TESTED (scope decision open).** `chat_conversations` (client PII: `client_name/email/phone`, `last_message`, `unread_count`, `assigned_to`) had RLS enabled with **one policy, UPDATE-only** — no SELECT. `LiveChat.tsx` reads it, so the agent view was deny-by-default and could not load. `chat_messages` had no SELECT or DELETE. | Fixed by `zzzzzzzzzzzzzzzzzzz_live_chat_read_closure.sql`: read follows business membership (matching the pre-existing UPDATE breadth); delete is dispatch-only. **Open product decision:** whether an assigned conversation should be readable only by `assigned_to` plus dispatch roles. | `tests/database/29_live_chat_read.sql` — member reads own conversation/messages, second business sees nothing, staff cannot delete, owner can read. Negative control (dropping the SELECT policy) fails, exit 3. | P1 |
| NTF-01 | Notification content confidentiality | **CLOSED — FIXED AND TESTED.** The concern was realised, and it was a cross-tenant WRITE, not the fan-out's own logic. `notifications.staff_id` has no foreign key and `notifications_member_manage` gates the row on `business_id` only, so a member of business B could insert `business_id=B, staff_id=<a staff row of business A>, channel='email'`. The insert passed RLS, then `notify_email_channel` resolved the recipient from `staff_id` and queued the email. MEASURED: the row persisted and `email_events` held `recipient = owner-a@ntf.test` with `business_id = B` — one tenant could send arbitrary text, over Avenize's verified sending domain, to another tenant's employee. | `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql`, two layers. (1) A `BEFORE INSERT` trigger refuses an authenticated writer whose recipient (`staff_id` or `user_id`) is not a member of the notification's business; verified against every legitimate writer first — client inserts pass a `staff_id` from the same business, the two RPC writers pass a `user_id` from a same-business participant, and no-JWT service-role/cron writers are deliberately not gated. (2) The email fan-out independently refuses to queue when the resolved address is not a member of the business — an email leaves the platform, so it does not trust that every writer passed layer 1. | `tests/database/38_notification_recipient_tenant.sql` (6 assertions, wired into `verify-local-ci.sh`): spoof refused + no email queued, legitimate same-tenant still inserts and queues, trusted no-JWT writer passes layer 1 but layer 2 blocks the out-of-tenant email, same-tenant-to-another-member still queues. Negative controls: dropping `enforce_notification_recipient_tenant_trg` fails GROUP 1 (exit 3); neutering the fan-out fails GROUP 3. | P0/P1 |
| COLLAB-01 | Realtime | **FOUNDATION EXISTS — JOURNEY UNVERIFIED.** Client subscribes to `notifications_changes`, `notifications`, `live-chat`, `health-check`. No subscription for the channel/conversation stacks. | Confirm message delivery/read state is consistent across clients; add subscriptions where messaging is wired. | Two clients stay consistent on send/read/delete. | P2 |
| COLLAB-02 | Message-to-task conversion | **CONFIRMED MISSING.** No message→task path in source; `tasks` and `task_comments` exist independently. | Build conversion on the existing `tasks` model with idempotency; a message must not mark a task complete. | Retry creates no duplicate task; the task's own workflow owns status. | P1 |
| COLLAB-03 | Collaboration insights | **BLOCKED / NOT YET AUDITED.** No aggregate operational-friction reporting located. | Build only from workflow outcomes (overdue handoffs, unowned requests, approval bottlenecks) — never from message volume or response speed. | Each insight states purpose, audience, source and limitations. | P2/P3 |

## Immediate execution order

1. **HD-01, MSG-04 … MSG-08** — done (fixed, tested, negative controls proven).
2. **LC-01** — missing SELECT policy on customer live chat (deny-by-default).
3. **MSG-02 / NTF-01** — retention/offboarding and notification confidentiality.
4. **COL-03** — staff directory field exposure.
5. **COL-01 / COL-02** — colleague discovery and reporting lines.
6. **HD-03** — handoff surface on the existing table.
7. **MSG-01 / COLLAB-02** — canonical conversation model, then conversion.
8. **COL-04 / COL-05 / MSG-03 / COLLAB-01 / COLLAB-03** — completeness.

## Evidence limitations

- Local database + source inspection only. Live production behaviour is
  **not** verified; see the production release-truth entry in
  `IN_APP_CAPABILITY_GAP_LEDGER.md`.
- Client-reference counts come from `grep` over `src/` and `supabase/functions/`
  and prove wiring, not correct behaviour.
