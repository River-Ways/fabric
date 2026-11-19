# DOMAIN: COMMUNICATION AND COLLABORATION

**Status:** Source-evidence inventory. No live production claim.
**Scope:** how people find each other, communicate in context, and turn a
conversation into accountable work. Consolidates with `NOTIFICATIONS.md`
(the notification rail) and `WORK.md` (tasks); this document does not restate
them.

**Evidence rule:** a table, component or migration proves the artifact exists.
A capability is *verified* only with repeatable authorization + persistence +
lifecycle evidence. See `docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md`.

## Purpose

Give every participant — not only the owner — a place to reach the right
colleague, discuss a business record in context, and convert a commitment into
tracked work with a named owner.

## Entities

The repository has separate conversation stores for separate user journeys.
This is an intentional domain boundary, not a reason to create another generic
message table. See
`docs/architecture/ADR-20261119-communication-conversation-boundaries.md`.

| Domain | Tables | Current client | Ownership |
|---|---|---|---|
| Internal team collaboration | `channels`, `channel_members`, `messages`, `message_reactions`, `channel_reads`, `channel_message_pins` | `src/pages/Chat.tsx` | Canonical Avenize Connect store. Direct messages use private channels created by `create_direct_channel`. |
| External customer support | `chat_conversations`, `chat_messages` | `src/pages/LiveChat.tsx` | Separate support store. It contains customer identity/contact data, assignment, status and customer/agent messages. |
| Record-context discussion | `comments`, `comment_attachments`, `task_comments`, `ticket_comments`, `portal_comments`, `home_block_comments`, `kb_page_comments` | `src/pages/CommentsAndTimeline.tsx` and feature-specific surfaces | Each comment remains scoped to its business record and existing authorization. |
| Meeting chat | `meeting_chat_messages` | `src/components/meeting/MeetingChatPanel.tsx` | Meeting-scoped store. Meeting participant and guest access remain authoritative. |

SMS, WhatsApp and Copilot messages remain in their integration or agent-specific
stores. Notifications are a delivery rail. Activity timeline is an event feed.
Neither is a conversation store. A future unified Connect inbox or search must
use permission-checked adapters; it must not copy private content into a wider
table or bypass the source model's authorization.

`ticket_comments` has RLS enabled with **zero policies** (deny-all) and no
client usage: a dead table, not a leak. Confirmed by direct `pg_class` read.

## States

- Channel thread: a root message can have replies in the same channel. Replies point to the root message; nested replies and cross-channel parent links are rejected by `20261119150000_message_thread_integrity.sql`. The migration and UI journey remain unverified until the database suite runs on the candidate commit.
- Message: created → (edited) → (deleted). No soft-delete or retention policy is
  defined in source; deletion semantics are **not yet specified**.
- Channel membership: member ↔ removed. Removal behaviour (history access,
  attachment access, search visibility) is **not yet specified**.
- Channel read receipts use `channel_reads`. `Chat.tsx` writes the caller's read time when a channel loads and when a new realtime message arrives. Migration `20261119160000_channel_read_state_authorization.sql` scopes writes to channels the caller can access. This code and its regression test remain unverified until the database suite runs.
- Channel @mentions use user IDs. The database removes inactive, cross-business, self, and non-member recipients before it sends alerts. Mention alerts use generic text and do not include private message content. See `20261119170000_message_mentions.sql`; verification remains pending.
- Message search runs across messages visible to the caller, relies on `messages` and `channels` RLS, and opens older results with their root thread. It does not bypass private-channel membership. Search verification remains pending.
- Message-to-task conversion uses the existing `tasks` table. `source_message_id` provides one-task-per-message idempotency; the RPC checks channel access and creates a normal `todo` task. Task status and assignment remain owned by the Tasks module. Verification remains pending.
- Team and department conversations use scoped private channels in the same canonical channel store. Membership is resolved from active `staff_assignments` rows and synchronized when assignments change; scoped-channel authorization also checks current assignment state. Migration `20261119270000_team_department_channels.sql` adds the server-side creation RPCs. The Chat UI exposes team and department channel creation. Test 28 Groups 25–31 cover assignment lifecycle, leadership access and membership synchronization, privilege removal, inactive scopes, staff offboarding/reactivation and cross-tenant denial; execution and browser verification remain pending.
- Channel message pins are shared within one channel. A member can pin a root message; the pinner or an owner/admin/manager can remove the pin. Pin visibility follows channel membership. Verification remains pending.
- Announcement channels use `channels.is_announcement`. Active business staff are auto-joined; only owners/admins/managers can create the channel or publish root announcements. Other members can reply in threads. This is enforced by RLS, not only by disabled UI controls. Migration and Test 28 Group 14 remain unverified.
- Instruction acknowledgement is **not modelled**. A delivered message, a read
  message and an acknowledged instruction are three different facts; `channel_reads`
  records read state only.

## User flows

- Channel messaging via `src/pages/Chat.tsx`.
- Direct and group conversations via the internal `channels` and `messages` model.
- Customer support conversations via `chat_conversations` and `chat_messages`.
- Record-context comments on tasks, tickets, portal records and KB pages.

## Permissions

- `messages`, `channels`, `channel_members`, `message_reactions`: RLS enabled
  (2–7 policies each).
- `chat_conversations` and `chat_messages`: RLS enabled; see the live-chat authorization regression suite.
- Notification payloads are governed by `NOTIFICATIONS.md`.

## Known gaps

See the ledger. Highest-priority open items: no defined message deletion/retention/offboarding semantics; no instruction-acknowledgement state; channel and customer-support realtime journeys still need multi-client verification; and message-to-task conversion, pinning and attachment lifecycle still need end-to-end verification. Notification recipient and read confidentiality fixes are recorded as closed in the ledger.
