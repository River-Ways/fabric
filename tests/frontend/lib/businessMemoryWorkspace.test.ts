import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const ask = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')
const panel = readFileSync(resolve(root, 'src/components/BusinessMemoryPanel.tsx'), 'utf8')
const client = readFileSync(resolve(root, 'src/lib/businessMemory.ts'), 'utf8')

describe('Sarah Business Memory is selected-business scoped', () => {
  it('does not expose memory actions before workspace restoration', () => {
    expect(ask).toContain('<BusinessMemoryPanel businessId={contextLoading ? null : businessId} />')
  })

  it('clears old business results when the selected business changes', () => {
    expect(panel).toContain('businessId')
    expect(panel).toMatch(/useEffect\([\s\S]*?businessId/)
    expect(panel).toContain('setResults([])')
  })

  it('sends the explicit business ID with all memory operations', () => {
    expect(client).toContain('business_id: input.businessId')
    expect(client).toContain('business_id: businessId')
    expect(client).toContain('deleteBusinessMemoryNote(sourceId: string, businessId: string)')
  })
})
