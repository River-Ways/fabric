# ADR: Communication and conversation boundaries

**Status:** Accepted for the Avenize Connect implementation.
**Date:** 2026-11-19
**Scope:** Internal collaboration, customer support, meeting chat, and record comments.
**Evidence:** Current client callers, database migrations, and the communication gap ledger. This decision does not claim production deployment.

## Context

The repository has several message-like data models. They serve different users and business lifecycles. Treating every model as one generic chat table would mix internal staff communication with customer personal data, meeting access, and record-specific permissions.

The source confirms:
- `src/pages/Chat.tsx` uses `channels`, `channel_members`, and `messages`. Direct messages are private `channels` created by `create_direct_channel(p_other_staff_id)`.
- `src/pages/LiveChat.tsx` uses `chat_conversations` and `chat_messages` for external customer support. The conversation contains customer identity and contact fields, assignment, status, unread count, and a support-message preview.
- `src/pages/CommentsAndTimeline.tsx` uses `comments` and `comment_attachments` for discussion attached to a business record.
- `src/components/meeting/MeetingChatPanel.tsx` uses `meeting_chat_messages` scoped to one meeting.
- Notifications and activity timeline are delivery/event surfaces. They are not conversation stores.

## Decision

### 1. Canonical internal team messaging

Use the existing channel model as the canonical persistence model for Avenize Connect internal conversations:

- `channels`
- `channel_members`
- `messages`
- `message_reactions`
- `channel_reads`
- `message_attachments` stores private channel-scoped file metadata; binary objects live in the private `message-attachments` bucket.
- Private Realtime presence uses `chat-presence:<channel UUID>` topics and `can_access_channel` authorization.

This model owns staff direct messages, group conversations, and public/private/team/project channels. Use `create_direct_channel` for one-to-one channel creation. Use channel membership and existing RLS as the authorization boundary.

Do not create a fourth general-purpose conversation table.

### 2. Customer support remains separate

Keep `chat_conversations` and `chat_messages` for customer-facing support conversations.

Reason: this model has a different identity boundary and lifecycle. It stores customer contact data, agent assignment, support status, and customer/agent sender types. Do not copy customer messages into internal staff channels. A future Connect surface may show an authorised link or summary, but it must re-check support permissions when opened.

### 3. Record comments remain attached to records

Keep `comments`, `comment_attachments`, and feature-specific comment tables for their existing records (tasks, tickets, portal items, knowledge-base pages, and similar records).

These comments use record-level access rules. Do not move them into `messages`. A future Connect surface may link to the record discussion, but it must not widen the record's access.

### 4. Meeting chat remains meeting-scoped

Keep `meeting_chat_messages` as the meeting conversation store. Meeting participants and guest access have different rules from staff channels. Do not copy meeting chat into internal channels automatically.

A meeting may link to an internal channel or create an action from a message only through an explicit, permission-checked workflow.

### 5. Other communication channels

Keep SMS, WhatsApp, Copilot and other integration-specific messages in their own domain stores unless a separate architecture decision proves a safe consolidation path. Do not treat `activity_timeline` or `notifications` as message storage.

## Connect integration rule

Avenize Connect is one user-facing collaboration experience, not one universal database table.

- Internal staff conversations are read and written through the channel model.
- Customer support, meeting chat and record comments retain their own source of truth and authorization.
- Cross-domain links use stable record identifiers and permission checks at the point of access.
- A unified search or inbox must query each source through its authorised path. It must not bypass RLS or copy private content into a broader table.
- Notifications contain only the minimum content needed for delivery. Opening a notification re-checks access to the source record.
- Message-to-task, meeting-action and CRM workflows preserve source-message provenance and use idempotency keys or equivalent duplicate protection.

## Consequences

- New Slack-like internal features belong in the channel model.
- Customer support improvements belong in the live-chat model.
- Record comments and meeting chat keep their own permission and lifecycle rules.
- Connect can present a consistent navigation and experience without flattening data or weakening authorization.
- The gap ledger must track each model's verification separately.

## Verification required

This ADR is based on source inspection. It does not certify runtime or production behaviour.

Before closing the architecture phase:
1. Verify all current callers and migrations for each listed model.
2. Verify RLS for each model, including cross-business and removed-member cases.
3. Verify that Connect links and search cannot expose content from a source the caller cannot open.
4. Add contract tests for any new cross-domain adapter.
5. Record exact-SHA results. Mark unavailable checks NOT RUN or BLOCKED.
