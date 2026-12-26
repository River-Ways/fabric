import { describe, expect, it, vi } from 'vitest'
import { createNativeAuthStorage, type LegacySessionStore, type NativeSecureStore } from '../../../src/lib/nativeAuthStorage'

describe('native Supabase auth storage', () => {
  const setup = () => {
    const secure = {
      getItem: vi.fn<NativeSecureStore['getItem']>(),
      setItem: vi.fn<NativeSecureStore['setItem']>(),
      removeItem: vi.fn<NativeSecureStore['removeItem']>(),
    }
    const legacy = {
      getItem: vi.fn<LegacySessionStore['getItem']>(),
      removeItem: vi.fn<LegacySessionStore['removeItem']>(),
    }
    const initialize = vi.fn().mockResolvedValue(undefined)
    return { secure, legacy, initialize, storage: createNativeAuthStorage(secure, legacy, initialize) }
  }

  it('prefers secure values and erases any stale plaintext copy', async () => {
    const { secure, legacy, storage } = setup()
    secure.getItem.mockResolvedValue('secure-session')
    legacy.getItem.mockReturnValue('old-session')

    await expect(storage.getItem('auth-token')).resolves.toBe('secure-session')
    expect(legacy.getItem).not.toHaveBeenCalled()
    expect(legacy.removeItem).toHaveBeenCalledWith('auth-token')
  })

  it('migrates a legacy session only after the secure write succeeds', async () => {
    const { secure, legacy, storage } = setup()
    secure.getItem.mockResolvedValue(null)
    secure.setItem.mockResolvedValue(undefined)
    legacy.getItem.mockReturnValue('legacy-session')

    await expect(storage.getItem('auth-token')).resolves.toBe('legacy-session')
    expect(secure.setItem).toHaveBeenCalledWith('auth-token', 'legacy-session')
    expect(legacy.removeItem).toHaveBeenCalledWith('auth-token')
  })

  it('fails closed when secure storage cannot be read', async () => {
    const { secure, legacy, storage } = setup()
    secure.getItem.mockRejectedValue(new Error('Keychain unavailable'))

    await expect(storage.getItem('auth-token')).rejects.toThrow('Keychain unavailable')
    expect(legacy.getItem).not.toHaveBeenCalled()
  })

  it('writes and removes sessions only through secure storage', async () => {
    const { secure, legacy, storage } = setup()
    secure.setItem.mockResolvedValue(undefined)
    secure.removeItem.mockResolvedValue(undefined)

    await storage.setItem('auth-token', 'new-session')
    await storage.removeItem('auth-token')

    expect(secure.setItem).toHaveBeenCalledWith('auth-token', 'new-session')
    expect(secure.removeItem).toHaveBeenCalledWith('auth-token')
    expect(legacy.removeItem).toHaveBeenCalledTimes(2)
  })

  it('initializes the platform store once for the adapter lifetime', async () => {
    const { secure, initialize, storage } = setup()
    secure.getItem.mockResolvedValue(null)

    await storage.getItem('one')
    await storage.getItem('two')

    expect(initialize).toHaveBeenCalledTimes(1)
  })
})
