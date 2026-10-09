import { describe, it, expect } from 'vitest'
import {
  resolveContactId,
  hasLinkedContact,
  countDealsForContact,
} from '../../../src/lib/dealContactLink'

const contacts = [
  { id: 'c1', full_name: 'Jane Buyer', email: 'jane@acme.test' },
  { id: 'c2', full_name: 'Sam Other', email: 'sam@other.test' },
  { id: 'c3', full_name: 'No Email Person', email: null },
]

describe('resolveContactId', () => {
  it('matches an existing contact by email', () => {
    expect(resolveContactId({ contact_name: 'Anyone', contact_email: 'jane@acme.test' }, contacts)).toBe('c1')
  })

  it('email match is case- and whitespace-insensitive', () => {
    expect(resolveContactId({ contact_email: '  JANE@ACME.TEST ' }, contacts)).toBe('c1')
  })

  it('falls back to name when the deal carries no email', () => {
    expect(resolveContactId({ contact_name: 'Jane Buyer' }, contacts)).toBe('c1')
  })

  it('prefers email over name when they disagree', () => {
    // The email is the stable identifier, so it must win.
    expect(resolveContactId({ contact_name: 'Sam Other', contact_email: 'jane@acme.test' }, contacts)).toBe('c1')
  })

  it('returns null when nothing matches, so a contact is created', () => {
    expect(resolveContactId({ contact_name: 'New Person', contact_email: 'new@x.test' }, contacts)).toBeNull()
  })

  it('does not match a blank email against a contact that also has no email', () => {
    // Otherwise every deal without an email would silently attach to
    // whichever existing contact happens to lack one too.
    expect(resolveContactId({ contact_name: 'Someone Else', contact_email: '' }, contacts)).toBeNull()
  })

  it('does not match an empty name', () => {
    expect(resolveContactId({ contact_name: '   ' }, contacts)).toBeNull()
  })

  it('handles an empty contact list', () => {
    expect(resolveContactId({ contact_name: 'X', contact_email: 'x@y.test' }, [])).toBeNull()
  })
})

describe('hasLinkedContact', () => {
  it('is true only for a real linked id', () => {
    expect(hasLinkedContact({ contact_id: 'c1' })).toBe(true)
    expect(hasLinkedContact({ contact_id: null })).toBe(false)
    expect(hasLinkedContact({ contact_id: '' })).toBe(false)
    expect(hasLinkedContact({})).toBe(false)
  })
})

describe('countDealsForContact', () => {
  it('counts only deals pointing at that contact', () => {
    const deals = [
      { contact_id: 'c1' },
      { contact_id: 'c1' },
      { contact_id: 'c2' },
      { contact_id: null },
    ]
    expect(countDealsForContact('c1', deals)).toBe(2)
    expect(countDealsForContact('c2', deals)).toBe(1)
    expect(countDealsForContact('c3', deals)).toBe(0)
  })
})
