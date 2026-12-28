export type DnsRecordType = 'A' | 'AAAA'
export type DnsResolver = (hostname: string, recordType: DnsRecordType) => Promise<string[]>

function ipv4Parts(address: string): number[] | null {
  const parts = address.split('.')
  if (parts.length !== 4 || parts.some((part) => !/^\d{1,3}$/.test(part))) return null
  const values = parts.map(Number)
  if (values.some((value) => value < 0 || value > 255)) return null
  return values
}

/** Treat special-use, non-global and private addresses as unsafe webhook targets. */
export function isGloballyRoutableAddress(address: string): boolean {
  const value = address.toLowerCase().replace(/^\[|\]$/g, '')

  if (value.includes('.')) {
    const v4 = ipv4Parts(value)
    if (!v4) return false
    const [a, b, c] = v4

    if (
      a === 0 || a === 10 || a === 127 || a >= 224 ||
      (a === 100 && b >= 64 && b <= 127) ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && ((b === 0 && (c === 0 || c === 2)) || b === 168 || (b === 88 && c === 99))) ||
      (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
      (a === 203 && b === 0 && c === 113)
    ) return false
    return true
  }

  if (!value.includes(':')) return false
  // Private/loopback/unspecified/link-local/multicast, IPv4-mapped,
  // transition, and documentation IPv6 ranges are not acceptable targets.
  if (
    value === '::' || value === '::1' ||
    value.startsWith('::ffff:') ||
    /^f[cd][0-9a-f]{0,2}:/i.test(value) ||
    /^fe[89ab][0-9a-f]:/i.test(value) ||
    /^ff[0-9a-f]{0,2}:/i.test(value) ||
    /^2001:db8:/i.test(value) ||
    /^2001:0000:/i.test(value) ||
    /^2002:/i.test(value)
  ) return false

  const first = value.split(':')[0]
  const firstWord = first ? Number.parseInt(first, 16) : 0
  // Only global-unicast 2000::/3 addresses are allowed.
  return Number.isFinite(firstWord) && firstWord >= 0x2000 && firstWord <= 0x3fff
}

export function isSafeWebhookUrlSyntax(rawUrl: string): boolean {
  try {
    const target = new URL(rawUrl)
    if (target.protocol !== 'https:' || target.username || target.password) return false
    const host = target.hostname.toLowerCase().replace(/\.$/, '')
    if (
      !host || !host.includes('.') ||
      host === 'localhost' || host.endsWith('.localhost') ||
      host.endsWith('.local') || host.endsWith('.internal') ||
      host.endsWith('.test') || host.endsWith('.invalid') || host.endsWith('.example')
    ) return false

    // Reject direct IP literals. DNS hostnames are resolved and every returned
    // address must be globally routable below. URL parsing canonicalizes
    // alternative IPv4 representations before hostname is checked here.
    if (host.startsWith('[') || host.includes(':') || ipv4Parts(host)) return false
    return true
  } catch {
    return false
  }
}

/**
 * Resolve every A/AAAA answer and fail closed if DNS fails, returns no address,
 * or returns even one non-global address. The caller must also disable redirects
 * on the actual fetch to prevent a public host redirecting into a private network.
 */
/**
 * Read at most maxBytes from an incoming request body. Returns null when the
 * declared or streamed body exceeds the limit, without buffering the remainder.
 */
export async function readBoundedRequestBody(request: Request, maxBytes: number): Promise<string | null> {
  if (!Number.isSafeInteger(maxBytes) || maxBytes < 0) {
    throw new RangeError('maxBytes must be a non-negative safe integer')
  }

  const contentLength = request.headers.get('content-length')
  if (contentLength !== null) {
    const declaredLength = Number(contentLength)
    if (Number.isFinite(declaredLength) && declaredLength > maxBytes) return null
  }

  if (!request.body) return ''
  const reader = request.body.getReader()
  const chunks: Uint8Array[] = []
  let total = 0
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      total += value.byteLength
      if (total > maxBytes) {
        await reader.cancel()
        return null
      }
      chunks.push(value)
    }
    const bytes = new Uint8Array(total)
    let offset = 0
    for (const chunk of chunks) {
      bytes.set(chunk, offset)
      offset += chunk.byteLength
    }
    return new TextDecoder().decode(bytes)
  } finally {
    reader.releaseLock()
  }
}

/**
 * Read at most maxBytes from a remote response body. Never buffer an
 * unbounded third-party response into Edge Function memory or delivery logs.
 */
export async function readBoundedResponseBody(response: Response, maxBytes: number): Promise<string> {
  if (!Number.isSafeInteger(maxBytes) || maxBytes < 0) {
    throw new RangeError('maxBytes must be a non-negative safe integer')
  }

  const contentLength = response.headers.get('content-length')
  if (contentLength !== null) {
    const declaredLength = Number(contentLength)
    if (Number.isFinite(declaredLength) && declaredLength > maxBytes) {
      await response.body?.cancel()
      return '[response body truncated: size limit exceeded]'
    }
  }

  if (!response.body) return ''
  const reader = response.body.getReader()
  const decoder = new TextDecoder()
  let total = 0
  let body = ''
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      total += value.byteLength
      if (total > maxBytes) {
        await reader.cancel()
        return '[response body truncated: size limit exceeded]'
      }
      body += decoder.decode(value, { stream: true })
    }
    return body + decoder.decode()
  } finally {
    reader.releaseLock()
  }
}

export async function isPublicWebhookTarget(
  rawUrl: string,
  resolveDns: DnsResolver,
): Promise<boolean> {
  if (!isSafeWebhookUrlSyntax(rawUrl)) return false
  const host = new URL(rawUrl).hostname.toLowerCase().replace(/\.$/, '')
  try {
    const [a, aaaa] = await Promise.all([
      resolveDns(host, 'A').catch(() => []),
      resolveDns(host, 'AAAA').catch(() => []),
    ])
    const addresses = [...a, ...aaaa]
    return addresses.length > 0 && addresses.every(isGloballyRoutableAddress)
  } catch {
    return false
  }
}
