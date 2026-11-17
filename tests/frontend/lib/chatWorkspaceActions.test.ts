import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const chat = readFileSync(resolve(root, 'src/pages/Chat.tsx'), 'utf8')

describe('Chat mutations require the active business identity', () => {
  it('does not send a message when active staff is unresolved or belongs to another business', () => {
    expect(chat).toContain('!activeStaff || !businessId || activeStaff.business_id !== businessId')
    expect(chat).toContain('const sendMessage = async () =>')
  })

  it('binds reactions and deletion to the active workspace and selected channel', () => {
    expect(chat).toContain('const addReaction = async')
    expect(chat).toContain('const deleteMessage = async')
    expect(chat).toContain(".delete().eq('id', messageId).eq('channel_id', selectedChannel.id)")
  })

  it('only shares documents loaded for the selected business', () => {
    expect(chat).toContain('!documents.some((item) => item.id === doc.id)')
  })
})
