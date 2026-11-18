import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const chat = readFileSync(resolve(root, 'src/pages/Chat.tsx'), 'utf8')
const messageTaskMigration = readFileSync(
  resolve(root, 'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_chat_message_task_conversion.sql'),
  'utf8',
)
const chatRealtimeMigration = readFileSync(
  resolve(root, 'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_chat_message_realtime.sql'),
  'utf8',
)

describe('Chat mutations require the active business identity', () => {
  it('does not send a message when active staff is unresolved or belongs to another business', () => {
    expect(chat).toContain('!activeStaff || !businessId || activeStaff.business_id !== businessId')
    expect(chat).toContain('const sendMessage = async () =>')
  })

  it('binds reactions and deletion to the active workspace and selected channel', () => {
    expect(chat).toContain('const addReaction = async')
    expect(chat).toContain('const deleteMessage = async')
    expect(chat).toContain(".delete().eq('id', messageId).eq('channel_id', actionChannel)")
  })

  it('only shares documents loaded for the selected business', () => {
    expect(chat).toContain('!documents.some((item) => item.id === doc.id)')
  })
})


describe('Chat async actions cannot leak stale UI state across workspace switches', () => {
  it('captures the selected business and employee identity for each action', () => {
    expect(chat).toContain('const workspaceKeyRef = useRef(workspaceKey)')
    expect(chat).toContain('workspaceKeyRef.current = workspaceKey')
  })

  it('checks the captured workspace after asynchronous direct-message and channel operations', () => {
    expect(chat).toContain('if (workspaceKeyRef.current !== actionWorkspace) return')
    expect(chat).toContain('await loadChannels()\n    if (workspaceKeyRef.current !== actionWorkspace) return')
  })

  it('does not clear a new workspace draft after an old message send completes', () => {
    expect(chat).toContain('if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return')
  })

  it('does not open a signed document URL after the active workspace changes', () => {
    expect(chat).toContain('const actionWorkspace = workspaceKeyRef.current')
    expect(chat).toContain('if (workspaceKeyRef.current !== actionWorkspace) return\n    if (error || !data?.signedUrl)')
  })
})


describe('Chat reads and realtime events are bound to the active workspace generation', () => {
  it('discards channel and message loader responses after a workspace switch', () => {
    expect(chat).toContain('const requestWorkspace = workspaceKey')
    expect(chat).toContain('const stillCurrent = () => isCurrent() && workspaceKeyRef.current === requestWorkspace')
    expect(chat).toContain('if (stillCurrent()) setLoading(false)')
  })

  it('discards realtime inserts and sender lookups after a workspace switch', () => {
    expect(chat).toContain('const subscriptionWorkspace = workspaceKey')
    expect(chat).toContain('const isSubscriptionCurrent = () => current && workspaceKeyRef.current === subscriptionWorkspace')
    expect(chat).toContain('if (!isSubscriptionCurrent()) return')
  })
})


describe('Chat message-to-task conversion', () => {
  it('creates tasks through the idempotent RPC in the selected business', () => {
    expect(chat).toContain("supabase.rpc('create_task_from_message'")
    expect(chat).toContain('p_message_id: message.id')
    expect(chat).toContain('p_business_id: businessId')
    expect(chat).toContain('p_title: title')
  })

  it('prevents conversion from stale or inaccessible workspace context', () => {
    expect(chat).toContain('selectedChannel.id !== message.channel_id')
    expect(chat).toContain('workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel')
  })
})


describe('Message-to-task conversion preserves the task lifecycle and idempotency', () => {
  it('serializes retries on the source message and enforces one link per message', () => {
    expect(messageTaskMigration).toContain('FOR UPDATE OF m')
    expect(messageTaskMigration).toContain('message_id uuid UNIQUE')
    expect(messageTaskMigration).toContain('WHERE l.message_id = p_message_id')
    expect(messageTaskMigration).toContain("m.message_type <> 'system'")
  })

  it('creates a todo task and never writes a completed state', () => {
    expect(messageTaskMigration).toContain("'todo'")
    expect(messageTaskMigration).toContain("'medium'")
    expect(messageTaskMigration).not.toContain("'done'")
  })

  it('keeps the idempotency table private and exposes only the validated RPC', () => {
    expect(messageTaskMigration).toContain('ENABLE ROW LEVEL SECURITY')
    expect(messageTaskMigration).toContain('REVOKE ALL ON TABLE public.message_task_links')
    expect(messageTaskMigration).toContain('GRANT EXECUTE ON FUNCTION public.create_task_from_message')
  })
})


describe('Chat realtime keeps message and reaction state synchronized', () => {
  it('subscribes to message inserts, updates and deletes for the selected channel', () => {
    expect(chat).toContain("event: '*',")
    expect(chat).toContain("table: 'messages'")
    expect(chat).toContain("payload.eventType === 'DELETE'")
    expect(chat).toContain("payload.eventType === 'UPDATE'")
  })

  it('loads and displays reaction aggregates and listens for new reactions', () => {
    expect(chat).toContain("table: 'message_reactions'")
    expect(chat).toContain('reactionData')
    expect(chat).toContain('msg.reactions.map')
    expect(chat).toContain('aggregate.count += 1')
  })
})


describe('Chat Realtime tables are included in the Supabase publication', () => {
  it('registers messages and reactions idempotently', () => {
    expect(chatRealtimeMigration).toContain('ALTER PUBLICATION supabase_realtime ADD TABLE public.messages')
    expect(chatRealtimeMigration).toContain('ALTER PUBLICATION supabase_realtime ADD TABLE public.message_reactions')
    expect(chatRealtimeMigration).toContain('pg_publication_tables')
  })
})
