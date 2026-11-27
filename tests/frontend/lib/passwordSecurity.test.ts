import { describe, expect, it, vi } from 'vitest'
import { checkPasswordCompromised, parsePwnedPasswordResponse } from '../../../src/lib/passwordSecurity'

describe('password security / HIBP k-anonymity contract', () => {
  it('matches a returned hash suffix and parses its prevalence count', () => {
    expect(
      parsePwnedPasswordResponse(
        '0018A45C4D1DEF81644B54AB7F969B88D65:1\n1E4C9B93F3F0682250B6CF8331B7EE68FD8:42',
        '1e4c9b93f3f0682250b6cf8331b7ee68fd8',
      ),
    ).toBe(42)
  })

  it('uses only the five-character hash prefix in the request and blocks a compromised password', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      text: async () => '1E4C9B93F3F0682250B6CF8331B7EE68FD8:123',
    })
    vi.stubGlobal('fetch', fetchMock)

    const result = await checkPasswordCompromised('password')

    expect(result).toEqual({ ok: false, compromised: true, count: 123 })
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(fetchMock.mock.calls[0][0]).toBe('https://api.pwnedpasswords.com/range/5BAA6')
    expect(fetchMock.mock.calls[0][1].headers).toEqual({
      Accept: 'text/plain',
      'Add-Padding': 'true',
    })
    expect(fetchMock.mock.calls[0][1].cache).toBe('no-store')
    expect(fetchMock.mock.calls[0][1].credentials).toBe('omit')
    expect(fetchMock.mock.calls[0][1].referrerPolicy).toBe('no-referrer')
  })

  it('fails closed when the screening response contains a malformed matching count', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      text: async () => '1E4C9B93F3F0682250B6CF8331B7EE68FD8:not-a-count',
    })
    vi.stubGlobal('fetch', fetchMock)

    await expect(checkPasswordCompromised('password')).resolves.toEqual({
      ok: false,
      compromised: false,
      unavailable: true,
    })
  })

  it('fails closed when the password screening service is unavailable', async () => {
    vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('network down')))

    await expect(checkPasswordCompromised('some-new-password')).resolves.toEqual({
      ok: false,
      compromised: false,
      unavailable: true,
    })
  })
  it('parses HIBP entries from LF and CRLF responses', () => {
    expect(parsePwnedPasswordResponse('AAAA:1\r\nBBBB:42\r\n', 'BBBB')).toBe(42)
    expect(parsePwnedPasswordResponse('AAAA:1\nBBBB:42\n', 'BBBB')).toBe(42)
  })

  it('fails closed when Web Crypto is unavailable', async () => {
    vi.stubGlobal('crypto', {})

    await expect(checkPasswordCompromised('some-new-password')).resolves.toEqual({
      ok: false,
      compromised: false,
      unavailable: true,
    })
  })

})
