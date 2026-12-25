import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const liveChat = readFileSync('src/pages/LiveChat.tsx', 'utf8')

describe('Live chat tenant mutation scope', () => {
  it('supplies the active business id required by the chat-message insert policy', () => {
    expect(liveChat).toMatch(/conversation_id: selectedConversation\.id,[\s\S]*?business_id: staff\.business_id/)
    expect(liveChat).toMatch(/selectedConversation\.business_id !== staff\.business_id/)
    expect(liveChat).toMatch(/sender_id: staff\.id/)
  })

  it('scopes assignment and close writes to the active business and manager roles', () => {
    expect(liveChat).toMatch(/conversation\.business_id !== staff\.business_id \|\| !\['owner', 'admin', 'manager'\]\.includes\(staff\.role\)/)
    expect(liveChat).toMatch(/\.update\(\{[\s\S]*?assigned_to: staff\.id,[\s\S]*?\.eq\('id', conversation\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/)
    expect(liveChat).toMatch(/\.update\(\{ status: 'closed' \}\)[\s\S]*?\.eq\('id', conversation\.id\)[\s\S]*?\.eq\('business_id', staff\.business_id\)/)
  })
})
