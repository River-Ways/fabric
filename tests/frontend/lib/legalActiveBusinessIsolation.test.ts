import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/Legal.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function Legal'), source.indexOf('function Signal'))
const modal = source.slice(source.indexOf('function NewContractModal'), source.indexOf('function Input'))

describe('Legal active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes contracts, cases, and obligations to the selected business', () => {
    expect(page).toContain(".from('legal_contracts').select('*').eq('business_id', businessId)")
    expect(page).toContain(".from('legal_cases').select('*').eq('business_id', businessId)")
    expect(page).toContain(".from('legal_obligations').select('*').eq('business_id', businessId)")
  })

  it('clears previous workspace data and ignores stale reads', () => {
    expect(page).toContain('setContracts([]); setCases([]); setObligations([])')
    expect(page).toContain('activeBusinessRef.current !== businessId')
  })

  it('keys the contract modal to the active workspace and guards stale saves', () => {
    expect(page).toContain('<NewContractModal key={bid}')
    expect(modal).toContain('activeBusinessRef.current !== bid')
  })

  it('validates contract value and date order before writing', () => {
    expect(modal).toContain('!Number.isFinite(contractValue) || contractValue < 0')
    expect(modal).toContain('form.end_date < form.start_date')
  })
})
