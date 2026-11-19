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

Messaging is currently **fragmented across three parallel stacks**. There is no
single canonical conversation model yet.

| Stack | Tables | Client use | Assessment |
|---|---|---|---|
| `005_chat` | `messages`, `channels`, `channel_members`, `message_reactions` | `messages` (4), `channels` (2), `channel_members` (1), `message_reactions` (1) | Live, channel-oriented |
| `046_missing_table_backfill` | `chat_conversations`, `chat_messages` | `chat_conversations` (3), `chat_messages` (2) | Live, DM/conversation-oriented |
| Domain-scoped comment tables | `comments`, `comment_attachments`, `task_comments`, `ticket_comments`, `portal_comments`, `home_block_comments`, `kb_page_comments`, `meeting_chat_messages` | varies per feature | Record-context discussion, not messaging |

`ticket_comments` has RLS enabled with **zero policies** (deny-all) and no
client usage: a dead table, not a leak. Confirmed by direct `pg_class` read.

## States

- Channel thread: a root message can have replies in the same channel. Replies point to the root message; nested replies and cross-channel parent links are rejected by `20261119150000_message_thread_integrity.sql`. The migration and UI journey remain unverified until the database suite runs on the candidate commit.
- Message: created → (edited) → (deleted). No soft-delete or retention policy is
  defined in source; deletion semantics are **not yet specified**.
- Channel membership: member ↔ removed. Removal behaviour (history access,
  attachment access, search visibility) is **not yet specified**.
- Instruction acknowledgement is **not modelled**. A delivered message, a read
  message and an acknowledged instruction are three different facts and the
  schema currently records at most the first two (via `channel_reads`).

## User flows

- Channel messaging via `src/pages/Chat.tsx`.
- Conversation/DM messaging via the `chat_conversations` stack.
- Record-context comments on tasks, tickets, portal records and KB pages.

## Permissions

- `messages`, `channels`, `channel_members`, `message_reactions`: RLS enabled
  (2–7 policies each).
- `chat_conversations` (1 policy), `chat_messages` (2 policies): RLS enabled.
- Notification payloads are governed by `NOTIFICATIONS.md`.

## Known gaps

See the ledger. Highest-priority open items: no canonical conversation model
(three stacks); no defined message deletion/retention/offboarding semantics; no
instruction-acknowledgement state; notification content is not permission-filtered
at construction time.
