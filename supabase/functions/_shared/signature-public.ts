export function isValidSignatureToken(value: unknown): value is string {
  return typeof value === 'string' && /^[0-9a-f]{64}$/.test(value)
}

export function isValidSignatureImage(value: unknown): value is string {
  return typeof value === 'string'
    && value.length <= 350_000
    && /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(value)
}

export function getSignatureDocumentPath(rawValue: unknown, businessId: string): string | null {
  if (typeof rawValue !== 'string' || !businessId) return null
  let path = rawValue.trim()
  if (!path) return null

  if (/^https?:\/\//i.test(path)) {
    try {
      const pathname = new URL(path).pathname
      if (/%2f|%5c|%2e/i.test(pathname)) return null
      const markers = [
        '/storage/v1/object/public/documents/',
        '/storage/v1/object/sign/documents/',
        '/storage/v1/object/authenticated/documents/',
      ]
      const marker = markers.find(candidate => pathname.includes(candidate))
      if (!marker) return null
      const index = pathname.indexOf(marker)
      path = decodeURIComponent(pathname.slice(index + marker.length))
    } catch {
      return null
    }
  } else if (path.startsWith('documents/')) {
    path = path.slice('documents/'.length)
  }

  if (path.includes('%')) return null
  const segments = path.split('/')
  if (segments.length < 3 || segments[0] !== businessId || segments[1] !== 'signatures') return null
  if (segments.some(segment => !segment || segment === '.' || segment === '..' || /[\\\u0000-\u001f]/.test(segment))) return null
  if (!/\.(pdf|png|jpe?g|webp)$/i.test(segments[segments.length - 1])) return null
  return path
}

export function maskSignerEmail(value: unknown): string {
  if (typeof value !== 'string') return ''
  const [local, domain, ...rest] = value.split('@')
  if (!local || !domain || rest.length) return ''
  return `${local.slice(0, 1)}***@${domain}`
}
