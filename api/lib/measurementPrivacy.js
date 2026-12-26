export const GOOGLE_TAG_ID = 'G-Y3Z19CEEP8'

const PAGE_LOCATION_PARAMS = new Set([
  'dl', 'dr', 'page_location', 'page_referrer', 'ep.page_location', 'ep.page_referrer',
])
const CAMPAIGN_PARAMS = new Set([
  'utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content',
  'gclid', 'gbraid', 'wbraid', 'fbclid',
])
const DIRECT_IDENTITY_PARAM = /(^|[._-])(email|phone|first_name|last_name|full_name|name|user_id|uid|uuid|address|postal_code|zip|birthday|ssn)(?:$|[._-])/i

function looksLikeDirectIdentifier(value) {
  const candidate = value.trim()
  return candidate.length > 100 ||
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(candidate) ||
    /^\+?\d{7,15}$/.test(candidate) ||
    /^[a-f0-9]{8}-[a-f0-9]{4}-[1-5][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(candidate) ||
    /^[A-Za-z0-9_-]{24,}$/.test(candidate)
}

function sanitizePageLocation(value, keepCampaign) {
  try {
    const parsed = new URL(value)
    if (parsed.protocol !== 'https:') return null
    let pathname = parsed.pathname
    const tokenRoutePrefixes = ['/sign/', '/join/', '/portal/', '/quote/', '/lead/']
    const tokenPrefix = tokenRoutePrefixes.find((prefix) => pathname.startsWith(prefix))
    if (tokenPrefix) {
      pathname = tokenPrefix.slice(0, -1) + '/'
    } else {
      pathname = pathname.split('/').map((segment) => {
        if (/^[a-f0-9]{8}-[a-f0-9]{4}-[1-5][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(segment)) return '[redacted]'
        if (/^[A-Za-z0-9_-]{24,}$/.test(segment) || /^\+?\d{7,15}$/.test(segment) || segment.includes('@')) return '[redacted]'
        return segment
      }).join('/')
    }
    const clean = new URL(parsed.origin + pathname)
    if (keepCampaign) {
      for (const [key, entry] of parsed.searchParams.entries()) {
        const normalizedKey = key.toLowerCase()
        if (CAMPAIGN_PARAMS.has(normalizedKey) && (!normalizedKey.startsWith('utm_') || !looksLikeDirectIdentifier(entry))) {
          clean.searchParams.append(key, entry)
        }
      }
    }
    return clean.toString()
  } catch {
    return null
  }
}

export function sanitizeMeasurementParams(params) {
  for (const [key, value] of Array.from(params.entries())) {
    const normalized = key.toLowerCase()
    if (PAGE_LOCATION_PARAMS.has(normalized)) {
      const clean = sanitizePageLocation(value, normalized === 'dl' || normalized === 'page_location' || normalized === 'ep.page_location')
      if (clean) params.set(key, clean)
      else params.delete(key)
    } else if (DIRECT_IDENTITY_PARAM.test(normalized)) {
      params.delete(key)
    }
  }
}

function sanitizeMeasurementJson(value) {
  if (Array.isArray(value)) return value.map(sanitizeMeasurementJson)
  if (!value || typeof value !== 'object') return value
  const output = {}
  for (const [key, entry] of Object.entries(value)) {
    const normalized = key.toLowerCase()
    if (DIRECT_IDENTITY_PARAM.test(normalized)) continue
    if (PAGE_LOCATION_PARAMS.has(normalized)) {
      const clean = typeof entry === 'string'
        ? sanitizePageLocation(entry, normalized === 'dl' || normalized === 'page_location' || normalized === 'ep.page_location')
        : null
      if (clean) output[key] = clean
      continue
    }
    output[key] = sanitizeMeasurementJson(entry)
  }
  return output
}

export function sanitizeMeasurementBody(raw, contentType) {
  if (!raw) return ''
  const normalizedType = (contentType ?? '').split(';')[0].trim().toLowerCase()
  if (normalizedType === 'application/x-www-form-urlencoded' || normalizedType === 'text/plain') {
    if (!raw.includes('=')) return null
    const params = new URLSearchParams(raw)
    sanitizeMeasurementParams(params)
    return params.toString()
  }
  if (normalizedType === 'application/json') {
    try {
      return JSON.stringify(sanitizeMeasurementJson(JSON.parse(raw)))
    } catch {
      return null
    }
  }
  return null
}

/**
 * Build a fixed-origin Google Tag Gateway target from the internal Vercel
 * rewrite. The client cannot choose the upstream host or escape /metrics/.
 */
export function buildGatewayTarget(incomingUrl) {
  const pathValues = incomingUrl.searchParams.getAll('path')
  if (pathValues.length !== 1) return null

  const targetPath = pathValues[0]
  if (typeof targetPath !== 'string' || !targetPath.startsWith('/metrics/') || targetPath.includes('\\')) return null

  let target
  try {
    target = new URL(targetPath, 'https://fps.goog')
  } catch {
    return null
  }
  if (target.origin !== 'https://fps.goog' || !target.pathname.startsWith('/metrics/') || target.pathname.includes('..')) return null

  const params = new URLSearchParams(incomingUrl.searchParams)
  params.delete('path')
  target.search = params.toString()
  sanitizeMeasurementParams(target.searchParams)

  if (target.pathname === '/metrics/' && target.searchParams.get('id') !== GOOGLE_TAG_ID) return null
  return target
}
