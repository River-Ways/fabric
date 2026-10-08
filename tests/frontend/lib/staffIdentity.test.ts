import { describe, expect, it } from 'vitest'
import {
  getStaffAvatar,
  getStaffDisplayName,
  getStaffInitials,
  STAFF_IDENTITY_SELECT,
} from '../../../src/lib/staffIdentity'

describe('staff identity contract', () => {
  it('prefers the canonical full name and avatar', () => {
    const staff = { id: '1', full_name: 'Ada Lovelace', name: 'Ada', avatar_url: 'https://example.test/a.png' }
    expect(getStaffDisplayName(staff)).toBe('Ada Lovelace')
    expect(getStaffAvatar(staff)).toBe('https://example.test/a.png')
    expect(getStaffInitials(staff)).toBe('AL')
  })

  it('falls back safely when profile fields are incomplete', () => {
    expect(getStaffDisplayName({ id: '1', email: 'ada@example.test' })).toBe('ada@example.test')
    expect(getStaffAvatar({ id: '1', avatar_url: '  ' })).toBeNull()
  })

  it('keeps avatar_url in the canonical selector', () => {
    expect(STAFF_IDENTITY_SELECT).toContain('avatar_url')
    expect(STAFF_IDENTITY_SELECT).toContain('user_id')
    expect(STAFF_IDENTITY_SELECT).toContain('business_id')
  })
})
