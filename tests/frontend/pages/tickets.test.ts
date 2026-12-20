import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const source = readFileSync(join(process.cwd(), 'src/pages/Tickets.tsx'), 'utf8')

describe('support ticket workflow', () => {
  it('creates tickets inside the signed-in staff member business', () => {
    const create = source.slice(source.indexOf('const createTicket'), source.indexOf('const sendReply'))
    expect(create).toMatch(/if \(!staff\?\.business_id\)/)
    expect(create).toMatch(/business_id: staff\.business_id/)
    expect(create).toMatch(/if \(error\)/)
  })

  it('does not show a failed ticket read as an empty inbox', () => {
    expect(source).toMatch(/const \[loadError, setLoadError\] = useState<string \| null>\(null\)/)
    expect(source).toMatch(/if \(error\) throw error/)
    expect(source).toMatch(/setLoadError\('Your tickets could not be loaded/)
    expect(source).toMatch(/\{loadError\}/)
    expect(source).toMatch(/onClick=\{loadTickets\}/)
  })

  it('reports failed reply reads instead of silently rendering no replies', () => {
    const details = source.slice(source.indexOf('const loadTicketDetails'), source.indexOf('const createTicket'))
    expect(details).toMatch(/if \(error\)/)
    expect(details).toMatch(/Ticket replies could not be loaded/)
  })
})
