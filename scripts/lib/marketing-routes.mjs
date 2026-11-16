/**
 * Derive the HTML artifacts required by the Cloudflare Worker from its
 * authoritative static marketing route set.
 */
export function getStaticMarketingArtifactPaths(workerSource) {
  const declaration = workerSource.match(
    /const STATIC_MARKETING_PAGES = new Set\\(\\[([\\s\\S]*?)\\n\\]\\)/,
  )
  if (!declaration) throw new Error('Cloudflare Worker static marketing route set was not found')

  const routes = [...declaration[1].matchAll(/'([^']+)'/g)].map((match) => match[1])
  if (routes.length === 0) throw new Error('Cloudflare Worker static marketing route set is empty')
  if (routes.some((route) => !route.startsWith('/') || route.includes('..'))) {
    throw new Error('Cloudflare Worker contains an invalid static marketing route')
  }
  if (new Set(routes).size !== routes.length) {
    throw new Error('Cloudflare Worker contains duplicate static marketing routes')
  }

  return routes.map((route) =>
    route === '/' ? 'dist/marketing/index.html' : `dist${route}/index.html`,
  )
}
