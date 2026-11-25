import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/CompanyWall.tsx', 'utf8')
const feedLoader = source.slice(source.indexOf('async function loadFeed'), source.indexOf('async function loadPolls'))
const pollLoader = source.slice(source.indexOf('async function loadPolls'), source.indexOf('async function vote'))
const voteAction = source.slice(source.indexOf('async function vote'), source.indexOf('async function createPoll'))
const createAction = source.slice(source.indexOf('async function createPoll'), source.indexOf('const filtered'))

describe('Company Wall active-business isolation', () => {
  it('uses the selected workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes culture feed and poll reads by business', () => {
    expect(feedLoader).toContain(".from('recognition').select('*').eq('business_id', businessId)")
    expect(feedLoader).toContain(".from('announcements').select('*').eq('business_id', businessId)")
    expect(feedLoader).toContain(".from('events').select('*').eq('business_id', businessId)")
    expect(pollLoader).toContain(".from('polls').select('*').eq('business_id', businessId)")
  })

  it('ignores stale reads after the selected workspace changes', () => {
    expect(feedLoader).toContain('activeBusinessRef.current !== businessId')
    expect(pollLoader).toContain('activeBusinessRef.current !== businessId')
  })

  it('only allows voting in a poll loaded for the active business', () => {
    expect(voteAction).toContain('polls.some(p => p.id === pollId && p.business_id === businessId)')
    expect(voteAction).toContain('business_id: businessId')
  })

  it('guards poll creation and completion against workspace switches', () => {
    expect(createAction).toContain('activeBusinessRef.current !== businessId')
    expect(createAction).toContain('business_id: businessId')
  })

  it('does not show default-business birthdays in a different selected subsidiary', () => {
    expect(feedLoader).toContain('businessId === staff?.business_id')
    expect(feedLoader).toContain("Promise.resolve({ data: [], error: null })")
  })
})
