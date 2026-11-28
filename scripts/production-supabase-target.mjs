const PRODUCTION_SUPABASE_HOST = 'kgsgqvatyleetyquffya.supabase.co'
export const PRODUCTION_SUPABASE_URL = `https://${PRODUCTION_SUPABASE_HOST}`

export function validateProductionSupabaseUrl(value) {
  if (typeof value !== 'string' || !value.trim()) {
    throw new TypeError('SUPABASE_URL is missing')
  }

  let parsed
  try {
    parsed = new URL(value.trim())
  } catch {
    throw new TypeError('SUPABASE_URL is malformed')
  }

  const authority = parsed.href.slice(parsed.href.indexOf('://') + 3).split(/[/?#]/, 1)[0]
  if (parsed.protocol !== 'https:') {
    throw new TypeError('production probes require HTTPS')
  }
  if (parsed.hostname.toLowerCase() !== PRODUCTION_SUPABASE_HOST) {
    throw new TypeError(`production probes are pinned to ${PRODUCTION_SUPABASE_HOST}`)
  }
  if (authority.includes('@')) {
    throw new TypeError('SUPABASE_URL must not contain user information')
  }
  if (parsed.port && parsed.port !== '443') {
    throw new TypeError('SUPABASE_URL must use the default HTTPS port')
  }
  if (parsed.pathname !== '/' || parsed.search || parsed.hash) {
    throw new TypeError('SUPABASE_URL must not contain a path, query, or fragment')
  }

  return PRODUCTION_SUPABASE_URL
}
