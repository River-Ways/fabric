import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const liveChat = readFileSync(resolve(root, 'src/pages/LiveChat.tsx'), 'utf8')
const migration = readFileSync(
  resolve(root, 'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_live_chat_selected_business_guard.sql'),
  'utf8',
)

describe('Live Chat uses the selected business and its direct staff identity', () => {
  it('waits for business restoration and active staff resolution before loading', () => {
    expect(liveChat).toContain('useActiveBusinessId(staff)')
    expect(liveChat).toContain('useActiveStaff()')
    expect(liveChat).toContain('useBusiness()')
    expect(liveChat).toContain('activeStaff.business_id !== businessId')
  })

  it('scopes conversation and message reads to the selected business', () => {
    expect(liveChat).toContain(".eq('business_id', businessId)")
    expect(liveChat).toContain(".eq('business_id', requestBusiness)")
    expect(liveChat).toContain("filter: `business_id=eq.${businessId}`")
  })

  it('attributes agent messages to the active staff row and selected business', () => {
    expect(liveChat).toContain('business_id: businessId')
    expect(liveChat).toContain('sender_id: activeStaff.id')
    expect(liveChat).toContain('sender_name: activeStaff.full_name')
  })

  it('constrains assignment and close actions to the selected business', () => {
    expect(liveChat).toContain(".eq('id', conversation.id)")
    expect(liveChat).toContain(".eq('business_id', businessId)")
    expect(liveChat).toContain('!canManage || conversation.business_id !== businessId')
  })

  it('discards async results after the user switches workspaces', () => {
    expect(liveChat).toContain('const workspaceKeyRef = useRef(workspaceKey)')
    expect(liveChat).toContain('if (workspaceKeyRef.current !== requestWorkspace) return')
    expect(liveChat).toContain('const subscriptionWorkspace = workspaceKey')
    expect(liveChat).toContain('setSelectedConversation(null)')
    expect(liveChat).toContain('setMessages([])')
  })

  it('does not apply a late message read or send to a different selected conversation', () => {
    expect(liveChat).toContain('selectedConversationIdRef.current = selectedConversation?.id ?? null')
    expect(liveChat).toContain('if (selectedConversationIdRef.current !== conversationId) return')
  })

  it('guards read-state writes by the active business and current conversation before and after the RPC', () => {
    expect(liveChat).toContain('activeStaff.business_id !== businessId')
    expect(liveChat).toContain('selectedConversationIdRef.current !== conversationId) return')
    expect(liveChat).toContain('workspaceKeyRef.current !== requestWorkspace ||\n          selectedConversationIdRef.current !== conversationId')
  })
})

describe('Live Chat database management policy is tenant-explicit', () => {
  it('uses the target conversation business rather than an arbitrary current staff row', () => {
    expect(migration).toContain('public.has_business_role(business_id')
    expect(migration).not.toContain('get_current_staff()')
  })

  it('keeps legacy nullable activity flags compatible in the read-state RPC', () => {
    expect(migration).toContain('s.active IS NOT FALSE')
    expect(migration).toContain('s.is_active IS NOT FALSE')
  })
})


describe('Live Chat realtime keeps the selected conversation current', () => {
  it('applies message insert, update and delete events only to the selected tenant conversation', () => {
    expect(liveChat).toContain("table: 'chat_messages', filter: `business_id=eq.${businessId}`")
    expect(liveChat).toContain("payload.eventType === 'DELETE'")
    expect(liveChat).toContain("payload.eventType === 'UPDATE'")
    expect(liveChat).toContain("msg.conversation_id !== selectedConversation.id")
  })
})
