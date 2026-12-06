import { describe, expect, it } from 'vitest'
import { clearPreSignupContext, readPreSignupContext, writePreSignupContext } from './preSignupContext'

function memoryStorage() {
  const values = new Map<string, string>()
  return {
    values,
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => { values.set(key, value) },
    removeItem: (key: string) => { values.delete(key) },
  }
}

describe('same-tab pre-signup context', () => {
  it('round-trips only bounded profile fields', () => {
    const storage = memoryStorage()
    writePreSignupContext({ businessName: '  Northwind Services  ', fullName: 'Ari', industry: 'services' }, storage)
    expect(readPreSignupContext(storage)).toMatchObject({
      businessName: 'Northwind Services',
      fullName: 'Ari',
      industry: 'services',
    })
  })

  it('does not expose passwords, tokens or arbitrary object fields', () => {
    const storage = memoryStorage()
    storage.setItem('avenize_pre_signup', JSON.stringify({
      businessName: 'Northwind',
      password: 'never-store',
      token: 'never-store',
      unexpected: 'discard',
    }))
    const context = readPreSignupContext(storage)
    expect(context).toEqual({
      businessName: 'Northwind',
      fullName: null,
      industry: null,
      teamSize: null,
      firstWin: null,
      capturedAt: null,
    })
  })

  it('clears the same-tab context after setup', () => {
    const storage = memoryStorage()
    writePreSignupContext({ fullName: 'Ari' }, storage)
    clearPreSignupContext(storage)
    expect(readPreSignupContext(storage)).toBeNull()
  })

  it('fails open when session storage is unavailable', () => {
    const broken = {
      getItem: () => { throw new Error('blocked') },
      setItem: () => { throw new Error('blocked') },
      removeItem: () => { throw new Error('blocked') },
    }
    expect(readPreSignupContext(broken)).toBeNull()
    expect(() => writePreSignupContext({ fullName: 'Ari' }, broken)).not.toThrow()
    expect(() => clearPreSignupContext(broken)).not.toThrow()
  })
})
