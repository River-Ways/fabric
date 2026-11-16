/**
 * Derive the HTML artifacts required by the Cloudflare Worker from its
 * authoritative static marketing route set.
 */
export function getStaticMarketingArtifactPaths(workerSource) {
  const declaration = workerSource.match(
    /const STATIC_MARKETING_PAGES = new Set\\(\\[([\\s\\S]*?)\\]\\)/,
  )
  if (!declaration) throw new Error('Cloudflare Worker static marketing route set was not found')

  const body = declaration[1]
  const entries = [...body.matchAll(/(["'])([^"'\\\\]*)\\1/g)]
  const remainder = body.replace(/(["'])([^"'\\\\]*)\\1/g, '').replace(/[\\s,]/g, '')
  if (remainder) throw new Error('Cloudflare Worker static marketing route set contains an unsupported entry')
  const routes = entries.map((match) => match[2])
  if (routes.length === 0) throw new Error('Cloudflare Worker static marketing route set is empty')
  if (routes.some((route) =>
    !route.startsWith('/') ||
    route.includes('\\\\') ||
    route.includes('//') ||
    route.includes('?') ||
    route.includes('#') ||
    route !== '/' && (route.endsWith('/') || route.split('/').some((segment) => segment === '.' || segment === '..'))
  )) {
    throw new Error('Cloudflare Worker contains an invalid static marketing route')
  }
  if (new Set(routes).size !== routes.length) {
    throw new Error('Cloudflare Worker contains duplicate static marketing routes')
  }

  return routes.map((route) =>
    route === '/' ? 'dist/marketing/index.html' : `dist${route}/index.html`,
  )
}
