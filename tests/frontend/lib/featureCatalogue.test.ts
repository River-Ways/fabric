import { describe, expect, it } from 'vitest'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
// @ts-expect-error — the worker is a Cloudflare module; esbuild resolves the import.
import worker from '../../../cloudflare/worker.ts'
import {
  ACCESS_COPY,
  ECOSYSTEM_GUARDRAILS,
  canRegisterInterest,
  FEATURES,
  FEATURE_BY_KEY,
  FEATURE_SECTIONS,
  FEATURE_STATUS_META,
  LAYERS,
  featuresForLayer,
  layerOf,
  publicFeatures,
  resolveFeatureAccess,
  searchFeatures,
  sectionsForLayer,
  type FeatureAccessContext,
} from '../../../src/lib/featureCatalogue'

const here = dirname(fileURLToPath(import.meta.url))
const root = resolve(here, '../../..')
const appSource = readFileSync(resolve(root, 'src/App.tsx'), 'utf8')
const publicDirectory = readFileSync(resolve(root, 'public/features/index.html'), 'utf8')

// Registered React Router paths. Nested routes under the /app parent are
// relative in App.tsx, so "/app/crm" is registered as path="crm".
const registeredPaths = new Set(
  [...appSource.matchAll(/path="([^"]+)"/g)].map((match) => match[1]),
)

function isRegisteredAppRoute(route: string): boolean {
  if (route === '/app') return registeredPaths.has('/app')
  if (route.startsWith('/app/')) return registeredPaths.has(route.slice('/app/'.length))
  return registeredPaths.has(route)
}

function recordingEnv() {
  const requested: string[] = []
  return {
    requested,
    env: {
      ASSETS: {
        async fetch(req: Request) {
          requested.push(new URL(req.url).pathname)
          return new Response('<html><title>page</title></html>', {
            status: 200,
            headers: { 'Content-Type': 'text/html' },
          })
        },
      },
    } as any,
  }
}

describe('feature catalogue contract', () => {
  it('has a unique key for every feature', () => {
    const keys = FEATURES.map((feature) => feature.key)
    expect(new Set(keys).size).toBe(keys.length)
    expect(FEATURE_BY_KEY.size).toBe(keys.length)
  })

  it('never claims an available feature without a route that exists in the router', () => {
    const missing = FEATURES.filter(
      (feature) => feature.status === 'available' && (!feature.route || !isRegisteredAppRoute(feature.route)),
    )
    expect(missing.map((feature) => `${feature.key}:${feature.route ?? 'no-route'}`)).toEqual([])
  })

  it('never gives an unreleased feature a route into the product', () => {
    const leaked = FEATURES.filter((feature) => feature.status !== 'available' && feature.route)
    expect(leaked.map((feature) => `${feature.key} -> ${feature.route}`)).toEqual([])
  })

  it('only references public pages that ship as real files', () => {
    for (const feature of publicFeatures()) {
      const file = resolve(root, `public${feature.publicPath}/index.html`)
      expect(existsSync(file), `${feature.key} points at ${feature.publicPath} with no file`).toBe(true)
      expect(publicDirectory).toContain(`href="${feature.publicPath}"`)
    }
  })

  it('serves every public feature page through the Cloudflare Worker allowlist', async () => {
    for (const feature of publicFeatures()) {
      const { requested, env } = recordingEnv()
      const response = await (worker as any).fetch(
        new Request(`https://avenize.com${feature.publicPath}`),
        env,
      )
      expect(response.status, feature.publicPath).toBe(200)
      expect(requested, feature.publicPath).toContain(`${feature.publicPath}/index.html`)
    }
  })

  it('serves the public directory itself through the Worker allowlist', async () => {
    const { requested, env } = recordingEnv()
    const response = await (worker as any).fetch(new Request('https://avenize.com/features'), env)
    expect(response.status).toBe(200)
    expect(requested).toContain('/features/index.html')
  })

  it('gives every feature a plain-language explanation and at least one outcome', () => {
    const incomplete = FEATURES.filter(
      (feature) =>
        !feature.name.trim() ||
        !feature.summary.trim() ||
        !feature.problem.trim() ||
        feature.outcomes.length === 0 ||
        feature.outcomes.some((outcome) => !outcome.trim()),
    )
    expect(incomplete.map((feature) => feature.key)).toEqual([])
  })

  it('keeps every status in the published vocabulary', () => {
    for (const feature of FEATURES) {
      expect(FEATURE_STATUS_META[feature.status]).toBeDefined()
      expect(feature.layer).toBe(layerOf(feature.status))
    }
  })

  it('does not reuse one route for two different features', () => {
    const routes = FEATURES.filter((feature) => feature.route).map((feature) => feature.route as string)
    expect(new Set(routes).size).toBe(routes.length)
  })

  it('covers all three layers and gives each a description', () => {
    for (const layer of LAYERS) {
      expect(sectionsForLayer(layer.id).length).toBeGreaterThan(0)
      expect(featuresForLayer(layer.id).length).toBeGreaterThan(0)
      expect(layer.description.length).toBeGreaterThan(20)
    }
  })

  it('keeps the ecosystem honest: every entry is post_ads and none is actionable', () => {
    const ecosystem = featuresForLayer('ecosystem')
    expect(ecosystem.length).toBeGreaterThan(0)
    for (const feature of ecosystem) {
      expect(feature.status).toBe('post_ads')
      expect(feature.route).toBeUndefined()
    }
    expect(ECOSYSTEM_GUARDRAILS.length).toBeGreaterThanOrEqual(4)
    expect(ECOSYSTEM_GUARDRAILS.join(' ')).toContain('never sold to advertisers')
  })

  it('marks the signed-in-only roadmap as unreleased and routeless', () => {
    const coming = featuresForLayer('coming')
    expect(coming.length).toBeGreaterThan(0)
    for (const feature of coming) {
      expect(feature.status).not.toBe('available')
      expect(feature.route).toBeUndefined()
    }
  })

  it('publishes exactly the documented marketing pages', () => {
    expect(publicFeatures().map((feature) => feature.publicPath).sort()).toEqual([
      '/features/accounting',
      '/features/automations',
      '/features/crm',
      '/features/finance',
      '/features/inventory',
      '/features/people',
      '/features/projects',
      '/features/tasks',
    ])
  })

  it('declares every section id once', () => {
    const ids = FEATURE_SECTIONS.map((section) => section.id)
    expect(new Set(ids).size).toBe(ids.length)
  })
})

describe('feature search', () => {
  it('returns the whole layer for an empty query', () => {
    expect(searchFeatures('', 'available')).toHaveLength(featuresForLayer('available').length)
  })

  it('matches name, summary and problem text case-insensitively', () => {
    expect(searchFeatures('CRM', 'available').some((match) => match.feature.key === 'crm')).toBe(true)
    expect(
      searchFeatures('stock-outs', 'available').some((match) => match.feature.key === 'inventory'),
    ).toBe(true)
    expect(
      searchFeatures('ADVERTISING', 'ecosystem').some((match) => match.feature.key === 'ads-studio'),
    ).toBe(true)
  })

  it('never leaks a result from another layer', () => {
    const ecosystemMatches = searchFeatures('marketplace', 'available')
    expect(ecosystemMatches.every((match) => match.section.layer === 'available')).toBe(true)
  })

  it('returns nothing for a query that matches no feature', () => {
    expect(searchFeatures('zzzz-no-such-feature', 'available')).toEqual([])
  })
})

describe('feature access resolution', () => {
  const base: FeatureAccessContext = {
    isToolAuthorized: () => true,
    isModuleAccessible: () => true,
    moduleStateKnown: true,
    isPrivileged: true,
  }

  it('opens an available feature when the tool and module are allowed', () => {
    expect(resolveFeatureAccess(FEATURE_BY_KEY.get('crm')!, base)).toBe('open')
  })

  it('reports a plan or role restriction before anything else', () => {
    expect(
      resolveFeatureAccess(FEATURE_BY_KEY.get('crm')!, { ...base, isToolAuthorized: () => false }),
    ).toBe('requires_access')
  })

  it('reports a module that is entitled but not ready as not enabled', () => {
    expect(
      resolveFeatureAccess(FEATURE_BY_KEY.get('crm')!, { ...base, isModuleAccessible: () => false }),
    ).toBe('not_enabled')
  })

  it('does not invent a restriction when the module list could not be read', () => {
    expect(
      resolveFeatureAccess(FEATURE_BY_KEY.get('crm')!, {
        ...base,
        isModuleAccessible: () => false,
        moduleStateKnown: false,
      }),
    ).toBe('open')
  })

  it('treats an owner-only feature as restricted for a non-privileged member', () => {
    expect(
      resolveFeatureAccess(FEATURE_BY_KEY.get('owner-intelligence')!, {
        ...base,
        isPrivileged: false,
      }),
    ).toBe('requires_access')
  })

  it('never opens an unreleased feature even when every permission passes', () => {
    expect(resolveFeatureAccess(FEATURE_BY_KEY.get('business-graph')!, base)).toBe('coming')
    expect(resolveFeatureAccess(FEATURE_BY_KEY.get('marketplace-products')!, base)).toBe('coming')
  })

  it('allows interest only for the near-term Coming layer, never for post-Ads direction', () => {
    for (const feature of featuresForLayer('coming')) expect(canRegisterInterest(feature)).toBe(true)
    for (const feature of featuresForLayer('ecosystem')) expect(canRegisterInterest(feature)).toBe(false)
    for (const feature of featuresForLayer('available')) expect(canRegisterInterest(feature)).toBe(false)
  })

  it('has copy for every access state', () => {
    for (const state of ['open', 'requires_access', 'not_enabled', 'coming'] as const) {
      expect(ACCESS_COPY[state].label.length).toBeGreaterThan(0)
      expect(ACCESS_COPY[state].hint.length).toBeGreaterThan(0)
    }
  })
})

describe('public directory boundary (avenize.com/features)', () => {
  const sitemap = readFileSync(resolve(root, 'public/sitemap.xml'), 'utf8')
  const robots = readFileSync(resolve(root, 'public/robots.txt'), 'utf8')
  const llms = readFileSync(resolve(root, 'public/llms.txt'), 'utf8')
  const released = publicFeatures()
  const unreleased = FEATURES.filter((feature) => feature.status !== 'available')

  const decode = (value: string) =>
    value
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&#39;/g, "'")
      .replace(/\s+/g, ' ')
      .trim()

  const cards = [...publicDirectory.matchAll(
    /<article class="card"><h3><a href="([^"]+)">([^<]+)<\/a><\/h3><p>([^<]+)<\/p><\/article>/g,
  )].map((match) => ({ href: match[1], name: decode(match[2]), summary: decode(match[3]) }))

  const headings = [...publicDirectory.matchAll(/<h[123][^>]*>([\s\S]*?)<\/h[123]>/g)].map((match) =>
    decode(match[1].replace(/<[^>]+>/g, '')),
  )

  it('gives every catalogue entry a unique name, so a public/private leak is detectable', () => {
    const names = FEATURES.map((feature) => feature.name.toLowerCase())
    expect(new Set(names).size).toBe(names.length)
  })

  it('renders exactly the released features that have a public page, with catalogue copy', () => {
    const expected = released.map((feature) => feature.publicPath!)
    expect(cards.map((card) => card.href).sort()).toEqual([...expected].sort())

    for (const feature of released) {
      const card = cards.find((entry) => entry.href === feature.publicPath)
      expect(card, `${feature.name} has no public card`).toBeTruthy()
      expect(card!.name).toBe(feature.name)
      // The catalogue is the only source of the description: if the page is
      // edited independently, this fails rather than letting the two drift.
      expect(card!.summary).toBe(feature.summary)
    }
  })

  it('does not enumerate Coming or Ecosystem capabilities in the post-Ads section', () => {
    const start = publicDirectory.indexOf('<h2>Where Avenize is heading</h2>')
    expect(start).toBeGreaterThan(-1)
    const end = publicDirectory.indexOf('</section>', start)
    const section = publicDirectory.slice(start, end).toLowerCase()

    for (const feature of unreleased) {
      const name = feature.name.toLowerCase()
      expect(section, `post-Ads section names "${feature.name}"`).not.toContain(name)
    }
  })

  it('does not present an unreleased feature as a heading, a link or metadata', () => {
    const metadata = [
      ...publicDirectory.matchAll(/<title>([\s\S]*?)<\/title>/g),
      ...publicDirectory.matchAll(/content="([^"]*)"/g),
    ]
      .map((match) => decode(match[1]))
      .join(' ')
      .toLowerCase()

    for (const feature of unreleased) {
      const name = feature.name.toLowerCase()
      expect(headings.map((heading) => heading.toLowerCase())).not.toContain(name)
      expect(metadata).not.toContain(name)
      expect(publicDirectory).not.toContain(`href="${feature.route ?? '/__none__'}"`)
      expect(publicDirectory).not.toContain(feature.key)
    }
  })

  it('names only real released features in the workspace list', () => {
    const paragraph = publicDirectory.match(/<p class="muted">([^<]+)<\/p>/)
    expect(paragraph).toBeTruthy()
    const listed = paragraph![1].split('·').map((entry) => entry.trim()).filter(Boolean)
    const releasedNames = new Set(featuresForLayer('available').map((feature) => feature.name))
    expect(listed.length).toBeGreaterThan(0)
    for (const name of listed) {
      expect(releasedNames.has(name), `"${name}" is not a released feature`).toBe(true)
    }
  })

  it('declares canonical, indexable metadata that agrees with itself', () => {
    expect(publicDirectory).toMatch(/<link rel="canonical" href="https:\/\/avenize\.com\/features"\s*\/?>/)
    expect(publicDirectory).toMatch(/<meta name="robots" content="index,follow"\s*\/?>/)
    expect(publicDirectory).toMatch(/<meta property="og:url" content="https:\/\/avenize\.com\/features"\s*\/?>/)
    expect(publicDirectory).toMatch(/<meta name="description" content="[^"]{40,}"\s*\/?>/)
    expect(publicDirectory).toMatch(/<meta property="og:title" content="[^"]+"\s*\/?>/)
  })

  it('lists the directory and every released detail page in the sitemap, and nothing unreleased', () => {
    const locs = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((match) => match[1])
    expect(locs).toContain('https://avenize.com/features')
    for (const feature of released) {
      expect(locs, `${feature.name} missing from sitemap`).toContain(`https://avenize.com${feature.publicPath}`)
    }
    for (const feature of unreleased) {
      expect(locs).not.toContain(`https://avenize.com/features/${feature.key}`)
    }
  })

  it('keeps the public directory crawlable and the authenticated directory out of the index', () => {
    expect(robots).not.toMatch(/^Disallow: \/features$/m)
    expect(robots).toMatch(/^Disallow: \/app$/m)
    expect(llms).toContain('https://avenize.com/features')
  })
})

describe('catalogue integrity', () => {
  it('uses unique keys as well as unique names', () => {
    const keys = FEATURES.map((feature) => feature.key)
    expect(new Set(keys).size).toBe(keys.length)
  })

  it('only relates features to features that exist', () => {
    const keys = new Set(FEATURES.map((feature) => feature.key))
    const dangling = FEATURES.flatMap((feature) =>
      (feature.related ?? [])
        .filter((related) => !keys.has(related))
        .map((related) => `${feature.key} → ${related}`),
    )
    expect(dangling).toEqual([])
  })

  it('never ships a status label that no feature uses', () => {
    const used = new Set(FEATURES.map((feature) => feature.status))
    const unused = Object.keys(FEATURE_STATUS_META).filter((status) => !used.has(status as never))
    expect(unused).toEqual([])
  })

  it('describes every released feature in terms a person can act on', () => {
    for (const feature of featuresForLayer('available')) {
      expect(feature.summary.length, `${feature.key} summary`).toBeGreaterThan(15)
      expect(feature.problem.length, `${feature.key} problem`).toBeGreaterThan(15)
      expect(feature.outcomes.length, `${feature.key} outcomes`).toBeGreaterThan(0)
      expect(feature.route, `${feature.key} route`).toMatch(/^\/app(\/|$)/)
    }
  })
})
