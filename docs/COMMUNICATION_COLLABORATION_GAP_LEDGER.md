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
| COL-04 | Team membership | **IMPLEMENTED — CI PENDING.** Reuses `staff_assignments` as the canonical membership relation; no parallel `team_members` table. New tenant-scoped SELECT policy and a SECURITY DEFINER integrity trigger reject cross-business staff/team/department/position links. Organization now displays members and lets owners/admins add or end assignments; Teams shows live member counts. | Verify role-based visibility, add/remove lifecycle, department derivation and cross-tenant denial with the new database and frontend tests. | `tests/database/50_team_membership_integrity.sql`; `tests/frontend/lib/teamMembership.test.ts`. Hosted CI still required before calling this closed. | P1 |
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
| MINI-01 | Minimized-chat notifications (LiveChat dock) | **CONFIRMED DEFECT — FIXED & TESTED (5 client defects; jsdom runtime verified, no real browser).** The only minimized chat surface in the repo is `LiveChat.tsx` (`/app/live-chat`, route `mg('chat', …)`). Source-verified defects: (1) **read-state desync** — `selectedConversation` was set once from the list and never re-derived after `fetchConversations()`, so a reply arriving while minimized (`unread_count` 0→1 via `chat_msg_touch_conv`, `046_missing_table_backfill.sql:117`) never re-fired the read effect and the badge stayed set; (2) **no restore cue** — the collapsed header rendered no unread indicator; (3) **minimize state was not persisted**; (4) the realtime effect depended on `selectedConversation`, re-subscribing the channel on every switch (missed-message window); (5) **duplicate read-write** — found only by rendering the page: because `fetchConversations()` re-derives the selected row into a NEW object on every realtime list event, an object-keyed effect fired `mark_chat_conversation_read` **once per event on a busy inbox**. No source-only reading of the file showed this; it took driving the component. | **FIXED.** The selection effect is keyed on `selectedConversationId` (a string), not the object, so a list refresh no longer re-writes read state; the timestamp-keyed `shouldClearUnread` effect handles the reply-that-lands-while-open case the id-keyed effect cannot see, and records the handled stamp so opening a conversation does not double-write; the collapsed header advertises the unread count with an `aria-label` (`minimizedUnreadCount`); minimize state persists in `localStorage`; the realtime effect is keyed on `staff.business_id` and reads the open conversation through `selectedIdRef`. Rules live in `src/lib/liveChatUnread.ts` (pure, unit-tested) and the page wiring is pinned by a rendered-DOM test. | **Two layers.** (a) `tests/frontend/lib/liveChatUnread.test.ts` — **15/15 PASS** on the rules; negative controls: removing the `last_message_at` guard → 2 failed, forcing the minimized cue to 0 → 2 failed. (b) `tests/frontend/pages/liveChatMinimized.runtime.test.tsx` — **7/7 PASS** rendering the real page with a stubbed Supabase client and captured realtime handlers: subscribes once (not per switch); the toggle has an accessible name and `aria-expanded`; minimize persists across unmount/remount; an inbound message while minimized renders the badge; restoring marks read and removes the cue; a message for a different conversation neither marks read nor appends to the open thread. **Negative controls on the rendered page:** removing the minimized cue → 2 failed; reverting persistence → 1 failed. Still NOT verified: a real browser (layout, overlap, touch targets, screen-reader output) — see below. | P1 |
| REPLICA-01 | Replica "Quality & Customer Experience Engine" | **NOT PRESENT IN THIS TREE — PREMISE CORRECTED.** `parity.py`, `imgdiff.py` and `contrast.py` do **not** exist anywhere in the repository (filename search + content grep across the whole tree excluding `node_modules`), and there is no replica directory. The only replica artifact is PR **#589** `docs(audit): Replica-assisted Ads Gate verification baseline` (branch `audit/replica-ads-gate-adaptation`, **OPEN/unmerged**, 3 files: `docs/audits/REPLICA_ADS_GATE_ADAPTATION.md`, `scripts/replica_ads_gate.py`, `tests/test_replica_ads_gate.py`) — a read-only process adaptation whose own body states "**Draft: not Ads Gate approval.**" | Do not cite `parity.py`/`imgdiff.py`/`contrast.py` as existing capability, and do not describe the replica as an operating engine. Either merge #589 (process gate only) or scope a real replica as new work. The verification assets that DO exist are `scripts/verify-local-ci.sh`, `scripts/verify-production.sh`, `scripts/verify_production_contract.py`, `scripts/verify_production_columns.py` and the Playwright UX suites — extend those rather than adding a parallel tool. | `git`/`grep` absence proof; PR #589 state read via GitHub API. | P2 |
| A11Y-01 | Minimize-toggle accessible name (LiveChat) | **CONFIRMED DEFECT — FIXED & TESTED (gate blind spot closed).** The desktop minimize/restore toggle in `LiveChat.tsx` was icon-only — `{isMinimized ? <Maximize2 … /> : <Minimize2 … />}` — with no `aria-label`, `aria-labelledby`, `title` or text child, so a screen reader announced only "button" (WCAG 2.2 AA 4.1.2 Name, Role, Value); the sibling mobile toggle carried `aria-label="Minimize chat"`, so the same control was labelled on one breakpoint and unlabelled on the other. `scripts/check-accessible-button-names.mjs` reported **total: 0** and PASSED: its documented rule treated "a dynamic child (`{label}`, `{t('x')}`, `{someVar}`) — assumed to render text" as a valid name, and a JSX ternary was classified as a dynamic child even when both branches render only icons. Tightening the detector exposed **15** unnamed icon-only buttons across the tree, not one (see *Risk / required work*). | **FIXED.** State-aware `aria-label` added to all 15 icon-only buttons: `LiveChat.tsx` (minimize/restore), `AuditLog.tsx`, `APIKeys.tsx`, `Join.tsx` ×2 (show/hide password + confirm), `UpdatePassword.tsx` ×2, `Webhooks.tsx` (reveal signing secret), `Knowledge.tsx`, `OKR.tsx`, `Organization.tsx`, `Organogram.tsx`, `MeetingCapture.tsx` ×2 (mic/camera, plus `aria-pressed`), `MeetingComponents.tsx` (camera), `riverways/SystemGovernanceSection.tsx`. The gate now strips JSX tags before looking for quoted strings (a tag's own `className="w-5 h-5"` was being read as a label) and splits top-level ternaries so the condition is never treated as text. **Two-part false negative worth remembering:** both the brace-stripping and the quoted-attribute matching had to be fixed; fixing only the first still reported 0. | `node scripts/check-accessible-button-names.mjs` → **`PASS: no button lacks an accessible name`** (was `total: 0` while hiding 15). `tests/frontend/lib/accessibleButtonNames.test.ts` **5/5 PASS**, including a negative control that injects a `{open ? <ChevronDown/> : <ChevronRight/>}` probe file and requires exit 1, then removes it and requires exit 0. Full suite **1388/1388**; `tsc -b --force` clean. | P2 |
| NTF-01 | Notification content confidentiality | **CLOSED — FIXED AND TESTED.** The concern was realised, and it was a cross-tenant WRITE, not the fan-out's own logic. `notifications.staff_id` has no foreign key and `notifications_member_manage` gates the row on `business_id` only, so a member of business B could insert `business_id=B, staff_id=<a staff row of business A>, channel='email'`. The insert passed RLS, then `notify_email_channel` resolved the recipient from `staff_id` and queued the email. MEASURED: the row persisted and `email_events` held `recipient = owner-a@ntf.test` with `business_id = B` — one tenant could send arbitrary text, over Avenize's verified sending domain, to another tenant's employee. | `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql`, two layers. (1) A `BEFORE INSERT` trigger refuses an authenticated writer whose recipient (`staff_id` or `user_id`) is not a member of the notification's business; verified against every legitimate writer first — client inserts pass a `staff_id` from the same business, the two RPC writers pass a `user_id` from a same-business participant, and no-JWT service-role/cron writers are deliberately not gated. (2) The email fan-out independently refuses to queue when the resolved address is not a member of the business — an email leaves the platform, so it does not trust that every writer passed layer 1. | `tests/database/38_notification_recipient_tenant.sql` (6 assertions, wired into `verify-local-ci.sh`): spoof refused + no email queued, legitimate same-tenant still inserts and queues, trusted no-JWT writer passes layer 1 but layer 2 blocks the out-of-tenant email, same-tenant-to-another-member still queues. Negative controls: dropping `enforce_notification_recipient_tenant_trg` fails GROUP 1 (exit 3); neutering the fan-out fails GROUP 3. **READ side (the same row's second half) — CLOSED.** `notifications_member_manage` was one `FOR ALL` policy whose USING clause also matched `business_id IN (SELECT s.business_id FROM get_current_staff())`, so every notification in a business was readable by every member of it; the app's own bell query (`.or('staff_id.eq.X,business_id.eq.Y')`) matched, so the leak was reachable from the UI. MEASURED: an owner's self-addressed confidential notification was read by a plain colleague (bare SELECT and the bell query both returned it). `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_read_confidentiality.sql` splits the policy per command — SELECT/UPDATE/DELETE recipient-scoped (`user_id = auth.uid()` OR `staff_id` is one of the caller's rows), INSERT left business-scoped so the meeting-invite path can still address a colleague (the recipient tenant guard runs first). Fail-closed: a future writer that sets neither id produces an invisible row, never a world-readable one. `NotificationBell` now reads the caller's own rows. | `tests/database/39_notification_read_confidentiality.sql` (7 assertions, wired into `verify-local-ci.sh`): recipient reads own, colleague cannot read/update another's, the bell query surfaces nothing, colleague still reads their own, colleague-addressed INSERT still works. Negative control: restoring the wide `notifications_member_manage` policy fails GROUP 1 (exit 3). | P0/P1 |
| COLLAB-01 | Realtime | **FOUNDATION EXISTS — JOURNEY UNVERIFIED.** Client subscribes to `notifications_changes`, `notifications`, `live-chat`, `health-check`. No subscription for the channel/conversation stacks. | Confirm message delivery/read state is consistent across clients; add subscriptions where messaging is wired. | Two clients stay consistent on send/read/delete. | P2 |
| COLLAB-02 | Message-to-task conversion | **CONFIRMED MISSING.** No message→task path in source; `tasks` and `task_comments` exist independently. | Build conversion on the existing `tasks` model with idempotency; a message must not mark a task complete. | Retry creates no duplicate task; the task's own workflow owns status. | P1 |
| COLLAB-03 | Collaboration insights | **BLOCKED / NOT YET AUDITED.** No aggregate operational-friction reporting located. | Build only from workflow outcomes (overdue handoffs, unowned requests, approval bottlenecks) — never from message volume or response speed. | Each insight states purpose, audience, source and limitations. | P2/P3 |
| LIVE-DB-01 | Live schema drift — release impact | **MEASURED 2026-10-25 with `SUPABASE_DB_URL` (read-only session, no writes).** The standing "live DB lags the chain" blocker is now quantified at OBJECT level rather than by version string. The version-string comparison is a **false signal**: 251 repo migration versions are absent from `supabase_migrations.schema_migrations`, but every one tested had its objects present live (e.g. `20240101000001`→`webhooks`, `20260101000005`→`can_access_module`, `20260824171000`→`business_search`, `20260923120000`→`set_metric_target` all PRESENT), so those files were applied under different ledger stamps. By object: repo defines **545 tables / 645 functions**; live has **537 / 641**. **45 tables and 77 functions exist in the chain but not live.** Release impact was then measured by whether the *frontend or an edge function* actually reaches them: **only 1 of the 45 tables** (`comment_attachments`) and **5 of the 77 functions** (`record_business_capture`, `staff_visible_birthdays`, `my_security_events`, `record_announcement_view`, `staff_hr_sensitive`) are called from `src/`; 2 more (`can_export_business_data`, `reconcile_email_campaign`) from edge functions. All 8 confirmed absent live by direct catalog query. | **Release impact is bounded, not fatal, but real.** `comment_attachments` breaks comment attachments in `CommentsAndTimeline.tsx` (2 sites; the read degrades to no attachments, the write path throws and is caught, leaving the uploaded object orphaned in storage). The 5 missing RPCs are on the security/HR surface: `my_security_events` (Security Center event list), `staff_hr_sensitive` / `staff_visible_birthdays` (HR field exposure paths), `record_announcement_view`, `record_business_capture`. Everything else in the chain is applied — the app is far healthier than the standing blocker implies. The remaining work is an **apply, not a build**: the missing objects are defined in committed migrations (`20261008103000_comment_attachments_and_mention_notifications.sql` and the convergence set). Applying the chain would also have to resolve the **251 version-string mismatches**, so the ledger's version bookkeeping must be reconciled before a blind `db push`. | Read-only psycopg2 probe against live: repo-vs-live object diff (545/645 vs 537/641), 8/8 client-reachable objects confirmed MISSING by `to_regclass` / `pg_proc`. Frontend reach measured by regex over `src/**/*.ts*` and `supabase/functions/**`. No writes performed (session forced `readonly=on`). | **P0 — blocks the ads gate.** Needs a reviewed apply plan with the version-mismatch reconciliation; owner credential now available. |

## Immediate execution order

1. **HD-01, MSG-04 … MSG-08** — done (fixed, tested, negative controls proven).
2. **LC-01** — done (read path fixed + tested; **open product decision** on assigned-conversation read scope).
3. **MINI-01** — done (4 client defects fixed; 15/15 tests + 2 negative controls). **Open decision carried over from LC-01.**
4. **A11Y-01** — done (15 unnamed icon-only buttons labelled; gate blind spot closed with a negative control).
5. **MSG-02 / NTF-01** — retention/offboarding and notification confidentiality (NTF-01 now closed).
6. **COL-03** — staff directory field exposure.
7. **COL-01 / COL-02** — colleague discovery and reporting lines.
8. **HD-03** — handoff surface on the existing table (**still open**: 0 client references, no route).
9. **MSG-01 / COLLAB-02** — canonical conversation model, then conversion.
10. **COL-04 / COL-05 / MSG-03 / COLLAB-01 / COLLAB-03** — completeness.
11. **REPLICA-01** — replica capability premise correction (PR #589 open); do not cite non-existent tooling.

### Immediate next step (live DB)

The owner credential (`SUPABASE_DB_URL`) is now available and verified
read-only. The remaining live work is an **apply, not a build**, and it must be
a reviewed plan — not a blind `db push` — because:

1. 45 tables + 77 functions in the chain are absent live (LIVE-DB-01), but only
   8 are reachable from the app, so the plan should apply the reachable set
   first and prove those 8;
2. the `schema_migrations` version bookkeeping does not match the repo filenames
   (251 mismatches), so replaying the chain blindly risks re-running DDL whose
   objects already exist and are shaped differently;
3. production writes require explicit authorisation — this pass deliberately
   performed none.

### Runtime verification status (real browser, 2026-10-25)

Executed against a real Chromium (Playwright 153.0.8010.12, headless shell)
with the dev server on `localhost:5173`:

| | count | meaning |
|---|---|---|
| passed | **42** | public surface: landing, pricing, navigation, visual system, tap targets, reduced-motion, horizontal-overflow |
| skipped | **34** | **all credential-gated, therefore UNVERIFIED** |

Every skip is guarded by `PRODUCTION_E2E=1` plus `E2E_EMAIL`/`E2E_PASSWORD`
(verified in `tests/ux/*.spec.ts`), and those secrets are **not** available in
this session — only `SUPABASE_DB_URL`, `GITHUB_TOKEN` and `OPENHANDS_API_KEY`
are. Skipped surfaces, by file:

- `gap-fill-modules` 11, `empty-states` 5, `production-auth-funnel` 4,
  `visual-regression` 4, `navigation` 3, `tap-targets` 3, `module-gate` 2,
  `keyboard-navigation` 1, `production-telemetry` 1.

**The minimized dock itself is therefore still NOT browser-verified.** It is
verified only at the jsdom level (11 runtime cases). Real-browser layout,
overlap, touch-target size, screen-reader output, two-tab behaviour and mobile
viewports all remain unverified and must be recorded as such.

**Cross-tab read state — now IMPLEMENTED, not merely documented as a limitation.**
The dock kept read state in React state, which is per-tab; there was no
cross-tab mechanism anywhere in `src/`. Added `shouldApplyRemoteRead()` +
`createReadSyncTransport()` (BroadcastChannel, falling back to `storage`
events) in `src/lib/liveChatUnread.ts`, wired into `LiveChat.tsx`. The rule
applies a remote read only when this tab still holds the exact stamp the other
tab cleared, so a message that arrived after the other tab's read stays unread.
7 new rules tests (22 in the file). **Negative control proven:** removing the
stamp guard fails exactly the "does NOT clear when this tab has received
something NEWER" case.

### Verification status (release impact)

Three tiers, kept separate so a lower tier is never read as a higher one.

**Tier 1 — source + unit (DONE).** MINI-01 rules (15/15) and A11Y-01 naming
(5/5), both with negative controls. `tsc` clean; full suite **1395/1395**.

**Tier 2 — rendered DOM (DONE, jsdom).** `liveChatMinimized.runtime.test.tsx`
**7/7** renders the real page with a stubbed Supabase client and captured
realtime handlers, and drives the actual interactions. This tier found defect (5)
above — the duplicate read-write — which source reading did not surface. Negative
controls on the rendered page: removing the minimized cue → 2 failed; reverting
persistence → 1 failed.

**Tier 3 — real browser / device (NOT DONE).** Chromium is installed in this
environment, but the remaining gaps are the ones jsdom cannot answer:

- visual layout, overlap and touch-target size of the collapsed dock;
- screen-reader announcement of the collapsed header and the badge;
- minimize → restore → minimize under realtime latency;
- read-state across **two tabs** — the client has no cross-tab sync for this
  surface, so this is a known functional gap, not merely untested;
- mobile viewport behaviour with a non-zero unread badge.

**Tier 4 — CI (UNAVAILABLE).** GitHub Actions is not allocating runners for this
repository: the latest run shows `runner_id=0`, `steps=0` — failure before runner
allocation, not a test result. The PR's checks are therefore red for an
infrastructure reason and cannot corroborate or refute the local evidence. Owner
action: Settings → Billing and plans → confirm the Actions spending limit/quota.

One decision also remains open from LC-01 and is not a client-state question:
whether an assigned conversation should be readable only by `assigned_to` plus
dispatch roles. `LiveChat.tsx` hides unassigned conversations in the UI, but
hiding is not access control — the RLS policy is the boundary and it currently
follows business membership.

### Open notification PRs — reconciliation (2026-10-25)

Checked current heads, files and diffs. All five are still **OPEN** and
individually `MERGEABLE` against their own bases; the problem is between them.

| PR | head | files | verdict |
|---|---|---|---|
| #556 | `e2af2d0c` | `NotificationBell.tsx`, recipient-contract test | distinct (personal attention) |
| #584 | `884e04db` | `NotificationBell.tsx`, loading test | **keeper** |
| #590 | `bb1e2e61` | `NotificationBell.tsx`, silent-mutation test | **duplicate of #584** |
| #586 | `8ec7cecd` | `NotificationsCenter.tsx` (different file) | distinct (center, not bell) |
| #589 | `262aa097` | docs only (replica ads-gate baseline) | distinct (docs) |

**#584 and #590 are two implementations of the same fix.** Both add
`loadError` state, a `requestVersion` ref used to discard stale responses, a
`staff?.id` guard, and a recipient-scoped filter to the *same* function in the
*same* file. Verified concretely: merging `pr590` onto `pr584` produces
`CONFLICT (content): Merge conflict in src/components/NotificationBell.tsx`.
They cannot both merge; merging both would also double the stale-response
guards, which is how a stale-response fix becomes a race.

**Recommended controlled order (not executed — awaiting review):**
1. #556 — smallest, distinct concern.
2. #584 — the load-failure/stale-response keeper; #590 closed as superseded
   with a pointer to #584, or rebased to contribute only its test.
3. #586 — different file, no overlap.
4. #589 — docs only.

**Not verified:** combined *behaviour*. Each PR is individually green, but
nothing has run the three together, and #584/#590 touch the same code path. The
stale-response guards must be re-run against the merged result before any of
these is considered release evidence. Do not merge on "no file-level conflict"
alone — #584 vs #590 proves file-level overlap can be exact.

### LIVE-DB-02 — export table enumeration is unguarded in production (P0)

Verified live 2026-10-25 by catalog query, not by reading source.

`public.list_exportable_business_tables()` is `SECURITY DEFINER`, owned by
`postgres`, ACL `{postgres=X/postgres,authenticated=X/postgres}`, and its live
body contains **no role check**. Any authenticated member — including a plain
`staff` member — can call it and enumerate **363 of the 376** business-id-bearing
tables in `public`, including `avenize_payroll_runs`, `payroll_records`,
`legal_contracts`, `financial_audit_events`, `payment_transactions` and `staff`.

- **Impact:** metadata disclosure (table names), not row reads — row access still
  depends on each table's RLS. It is an authorization bypass of the export
  surface: it tells a non-privileged member which restricted tables to target.
- **Provenance:** `20260929080000_full_data_export_closeout.sql:18-25` created it
  unguarded and granted it to `authenticated`. The guard was written later in
  `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`, which was never
  applied live.
- **Fix:** isolated migration
  `zzzzzzzzzzzzzzzzzzzzz_export_table_enumeration_p0_closure.sql` (one
  `CREATE OR REPLACE` + grant preservation + fail-closed verification). The 18
  other statements of the closure file are deliberately excluded — they are
  functional work, not this P0.
- **`authenticated` KEEPS EXECUTE** — the export edge function calls this RPC with
  the *caller's* JWT (`export-business-data/index.ts:84,140`), so revocation would
  break the flow; the fix is a role check inside the body.
- **Evidence:** scratch `postgres:15` — `staff` 3 tables → **0**, owner 3 → 3,
  `anon` denied; idempotent ×3; `prosecdef` and ACL unchanged. Negative control
  proven: reverting the body fails
  `tests/database/45_export_table_enumeration.sql` with
  `P0 NOT CLOSED: a plain staff member enumerated 3 table name(s)`.
- **Related finding:** the export *feature* is already non-functional live —
  `can_export_business_data`, `can_export_scoped_data` and
  `export_authority_for_user` are all ABSENT, so the edge function returns 500
  `authorization_check_failed` before reaching table discovery. Restoring export
  is separate functional work needing its own authorization.
- **Status: CLOSED — applied to production 2026-10-25 under explicit owner
  authorization, scope limited to this single function replacement.**

### LIVE-DB-02 closure — what was actually done

**Target revalidation (authorization precondition).** My first fingerprint check
reported a MISMATCH (`3c5a8205…` vs the reviewed `4db96fcb…`). Investigated rather
than proceeding: the mismatch was **my instrument, not the target** — the original
fingerprint hashed `inet_server_addr()`, which is connection-dependent and returned
an IPv6 address this session. Replaced with a stable fingerprint over
`pg_control_system().system_identifier` = `7666052913346410626` →
`bcb5ef851593548a`. Target identity then corroborated by **11/11 independent state
checks**: 655 public functions, 537 public tables, 1295 RLS policies, and all 8
reviewed missing objects (`record_business_capture`, `staff_visible_birthdays`,
`my_security_events`, `record_announcement_view`, `staff_hr_sensitive`,
`can_export_business_data`, `reconcile_email_campaign`, `comment_attachments`)
absent exactly as recorded. A rolled-back DDL probe confirmed write capability
without persisting anything.

**Change applied.** Only `zzzzzzzzzzzzzzzzzzzzz_export_table_enumeration_p0_closure.sql`
(4 statements: 1 `CREATE OR REPLACE`, 1 `REVOKE`, 2 `DO`). Executed inside a single
transaction and **verified before commit** — any failed check would have rolled
back. No other closure statement, no export restoration, no history replay, no
ledger write.

**In-transaction verification (12/12, then committed):** guard present;
role check references `owner`; `SECURITY DEFINER` preserved; owner `postgres`;
ACL preserves both `authenticated=X` and `postgres=X`; a **real production owner**
sees >0 tables; a non-owner principal sees **0**; `anon` → `permission denied`;
discovery still includes business tables and still excludes the restricted set;
public function count unchanged at 655.

**Independent post-change verification (fresh read-only connection):** guard
present `True`; `prosecdef` `True`; owner `postgres`; ACL
`{postgres=X/postgres,authenticated=X/postgres}`; functions 655; tables 537;
policies 1295.

**LIVE negative control (proven, then rolled back):** reverting to the pre-fix body
inside a transaction makes a non-owner see **363 tables**; rolled back, so the fix
remains. This proves the guard is what denies, not some unrelated condition.

**Residual risk — stated plainly:**
- **The exposed population on this database was 0.** All 39 production members are
  `owner`; there are zero non-owner/admin members. The defect was real and live but
  had not been exploited by any existing principal. Severity is therefore lower
  than a tenant-wide leak, while the authorization bypass itself was genuine.
- **Recovery remains unverified.** No PITR restore has been exercised. This change
  was made reversible by a targeted rollback artifact
  (`/tmp/p0_rollback.sql`, the exact pre-change definition, sha256 `dc9870fd…`)
  rather than relying on PITR. It is a single idempotent function replacement.
- **Export restoration is untouched and still broken** — `can_export_business_data`
  and its two siblings remain absent; the edge function still returns 500. Separate
  workstream, separate authorization.

### Recovery — EXERCISED 2026-10-25 (schema path proven; PITR still unproven)

Full procedure and evidence: `docs/operations/DATABASE_RECOVERY_RUNBOOK.md`.

**Now known:** WAL archiving is genuinely healthy — **46,607 segments archived, 0
failures**, last at 16:47Z, via `archive_command = /usr/bin/admin-mgr wal-push`
(WAL-G), `archive_mode=on`, `wal_level=logical`, `archive_timeout=120s`.

**Exercised:** a logical restore into an isolated PostgreSQL 17 container produced
an **exact structural match** with production — 537 tables / 655 functions / 1295
policies, **0 objects missing or extra in either direction** (set comparison, not
count comparison). Security posture verified identical: 557 SECURITY DEFINER
functions, 537 RLS-enabled tables, and the P0 export guard intact and correctly
denying a non-owner **inside the restored database**.

**Failure modes found:** stock `postgres:17` lacks PostGIS, so the restore silently
dropped the two geofencing tables plus `create_field_visit(...)` — 35 cascading
errors, reduced to 9 (all Supabase-managed extensions) after installing
`postgresql-17-postgis-3`. Also corrected my own error detection: `grep '^ERROR'`
reported **0** while the true count was **35**, because `psql -f` prefixes errors
with `filename:line:`.

**Still NOT proven — do not read this as full recovery:**
- **No data was restored.** The exercise is `--schema-only`; data-recovery
  behaviour and restore duration are unmeasured.
- **PITR was not exercised.** It is performed inside Supabase and is not
  client-executable; it needs the dashboard or Management API. Archiving is healthy,
  but "archiving works" is not "restore works".
- **The PITR retention window is unknown** — a plan-level dashboard setting not
  exposed via SQL. So the achievable recovery point is still unknown.

**To close:** read the PITR window from the dashboard, then run one dashboard-driven
PITR restore into a throwaway Supabase project and re-run the reconciliation.

## Open external dependencies (notification/chat workstream)

- **PR #556** `feat(notifications): surface important personal attention items` — **OPEN, unmerged** (2 files, +236/-38).
- **PR #584** `fix(notifications): recover from load failures and isolate recipient inbox` — **OPEN, unmerged** (2 files, +401/-39).
- **PR #586** `Fix notification center loading failures`, **PR #590** `fix(notifications): retry failed bell loads and isolate recipient responses` — **OPEN, unmerged**.
- **PR #589** `docs(audit): Replica-assisted Ads Gate verification baseline` — **OPEN, unmerged**; process-only.

None of these are minimized-chat work, and none is merged, so they cannot be
cited as evidence that minimized-chat notifications are complete.

## Evidence limitations

- The MINI-01 / A11Y-01 findings are source + unit + **jsdom rendered-DOM**
  verified. jsdom is not a browser: it cannot show layout, overlap, touch-target
  size, screen-reader output or realtime latency. Those remain unverified.
- The **live schema drift** row (LIVE-DB-01) *is* live-verified: it comes from a
  read-only session against the production database on 2026-10-25, not from
  local inspection. No writes were performed.
- Client-reference counts come from `grep` over `src/` and `supabase/functions/`
  and prove wiring, not correct behaviour. A reach count is an upper bound on
  impact: an unreferenced object may still be reached dynamically.
- **Version-string comparison against `schema_migrations` is not a reliable drift
  signal** for this database. 251 repo versions are absent from the ledger while
  their objects are present, so the ledger stamps do not track the repo filenames.
  Measure drift by object (catalog) until the bookkeeping is reconciled.
- CI has been unable to corroborate anything: GitHub Actions allocates no runner
  (`runner_id=0`, `steps=0` — failure before runner allocation). Local evidence is
  what these rows rest on.
