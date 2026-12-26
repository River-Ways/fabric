import { describe, it, expect } from 'vitest'
import { spawnSync } from 'node:child_process'
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * The deployment contract.
 *
 * These lock the properties that decide whether a release actually reaches
 * users. Each one corresponds to a defect that was found and fixed, so a
 * regression fails here rather than in production.
 */
describe('deployment contract', () => {
  describe('Cloudflare is the production path', () => {
    it('wrangler routes both production custom domains', () => {
      const wrangler = read('wrangler.jsonc')
      expect(wrangler).toMatch(/"pattern":\s*"avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"pattern":\s*"app\.avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"not_found_handling":\s*"single-page-application"/)
    })

    it('serves nested pre-rendered SEO pages instead of falling back to the SPA shell', () => {
      const worker = read('cloudflare/worker.ts')
      expect(worker).toContain("const STATIC_MARKETING_PREFIXES = ['/answers/', '/alternatives/', '/compare/']")
      expect(worker).toContain('STATIC_MARKETING_PREFIXES.some')
      expect(worker).toContain("if (isStaticPrefix && !isKnownStaticPage) return new Response('Not Found', { status: 404 })")
      expect(worker).toContain("'/alternatives/salesforce'")
      expect(worker).toContain("'/answers/replace-multiple-business-apps'")
      expect(worker).toContain("'/compare/avenize-vs-salesforce'")
      expect(worker).toContain('if (staticPage) return withSecurityHeaders(staticPage, host, url.pathname)')
      expect(worker).not.toContain('if (staticPage?.ok)')
      for (const path of [
        'public/alternatives/zoho/index.html',
        'public/answers/what-is-avenize/index.html',
        'public/compare/avenize-vs-zoho/index.html',
      ]) expect(existsSync(resolve(path)), path).toBe(true)
    })

    it('the deploy script preserves the current Cloudflare path until approved Vercel cutover', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts['deploy']).toBe('npm run deploy:cloudflare')
      expect(pkg.scripts['deploy:cloudflare']).toContain('wrangler')
      expect(JSON.stringify(pkg.scripts)).not.toMatch(/vercel\s+(deploy|--prod)/)
    })
  })

  describe('Vercel candidate stays gated until cutover and has its own safe SPA surface', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('automatic Vercel Git deployments stay gated pending candidate validation and explicit cutover', () => {
      expect(vercel.git.deploymentEnabled).toBe(false)
      expect(vercel).not.toHaveProperty('//')
      expect(vercel.ignoreCommand).toContain('vercel-ignore-command.mjs')
    })

    it('the ignore hook skips Production/main and permits controlled non-production Previews', () => {
      const script = 'scripts/vercel-ignore-command.mjs'
      const run = (vars: Record<string, string>) => spawnSync(process.execPath, [script], {
        env: { ...process.env, ...vars },
      }).status

      expect(run({ VERCEL_ENV: 'production', VERCEL_GIT_COMMIT_REF: 'main' })).toBe(0)
      expect(run({ VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'main' })).toBe(0)
      expect(run({ VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feat/candidate' })).toBe(1)
      expect(run({})).toBe(0)
    })

    it('preserves host routing, SPA routes and candidate security headers', () => {
      expect(vercel.redirects).toContainEqual({
        source: '/',
        has: [{ type: 'host', value: 'app.avenize.com' }],
        destination: '/app',
        permanent: false,
      })
      expect(vercel.redirects).toContainEqual({
        source: '/signup',
        has: [{ type: 'host', value: 'avenize.com' }],
        destination: 'https://app.avenize.com/signup',
        permanent: true,
      })
      expect(vercel.rewrites).toContainEqual({
        source: '/(.*)',
        has: [{ type: 'host', value: 'app.avenize.com' }],
        destination: '/index.html',
      })
      for (const route of ['/signup', '/login', '/forgot-password', '/auth/callback', '/app/:path*']) {
        expect(vercel.rewrites.some((rule: { source: string; destination: string }) =>
          rule.source === route && rule.destination === '/index.html'
        ), route).toBe(true)
      }
      const headerRule = vercel.headers.find((rule: { source: string }) => rule.source === '/(.*)')
      expect(headerRule).toBeDefined()
      const headers = Object.fromEntries(headerRule.headers.map((header: { key: string; value: string }) => [header.key, header.value]))
      expect(headers['X-Content-Type-Options']).toBe('nosniff')
      expect(headers['X-Frame-Options']).toBe('DENY')
      expect(headers['Strict-Transport-Security']).toContain('max-age=63072000')
      expect(headers['Content-Security-Policy']).toContain("frame-ancestors 'none'")
      expect(headers['Content-Security-Policy']).not.toContain('unsafe-inline')
    })
  })

  describe('the deploy artifact is verified before it is published', () => {
    it('the build verifier checks bundle configuration, not just index.html', () => {
      const script = read('scripts/verify-cloudflare-build.mjs')
      expect(script).toContain('inspectBundle')
      expect(script).toContain('bundleProblems')
      // The marketing routes the Worker rewrites to `<page>/index.html`.
      expect(script).toContain('dist/pricing/index.html')
      expect(script).toContain('dist/robots.txt')
    })

    it('the OCR runtime assets are asserted with the artifact', () => {
      // Receipts.tsx loads tesseract from the app origin, so these must ship.
      const script = read('scripts/verify-cloudflare-build.mjs')
      expect(script).toContain('dist/tesseract/worker.min.js')
      expect(script).toContain('dist/tesseract/lang/eng.traineddata.gz')
      // And the vendored source they are copied from must exist.
      expect(existsSync(resolve('public/tesseract/worker.min.js'))).toBe(true)
    })

    it('pre-rendered pages get social metadata from their own canonical/title', () => {
      const gen = read('scripts/ensure-social-metadata.mjs')
      // Adds what is missing; never rewrites a tag the page already states.
      expect(gen).toContain('summary_large_image')
      expect(gen).toContain('og:url')
      expect(gen).toContain('twitter:card')
      // og:url is derived from the canonical, so a share cannot mis-point.
      expect(gen).toContain('canonicalUrl')
      // It must run as part of the production build.
      expect(JSON.parse(read('package.json')).scripts.build).toContain('ensure-social-metadata.mjs')
      // And the deploy verifier must reject a page without a preview.
      expect(read('scripts/verify-cloudflare-build.mjs')).toContain('has no twitter:card')
    })

    it('the bundle reader rejects the placeholder fallback', () => {
      const lib = read('scripts/lib/bundle-env.mjs')
      expect(lib).toContain('placeholder.supabase.co')
      expect(lib).toMatch(/VITE_SUPABASE_URL was not set at build time/)
      expect(lib).toMatch(/VITE_SUPABASE_ANON_KEY was not set at build time/)
    })

    it('web and native share one implementation of that check', () => {
      const native = read('scripts/verify-native-bundle-env.mjs')
      expect(native).toContain("from './lib/bundle-env.mjs'")
    })

    it('both Cloudflare deploy workflows run the artifact verifier', () => {
      expect(read('.github/workflows/cloudflare-production.yml')).toContain('deploy:cloudflare')
      expect(read('.github/workflows/cloudflare-preview.yml')).toContain('verify:cloudflare-build')
    })
  })

  describe('build-time environment contract', () => {
    it('production embeds Supabase config while public PR previews deliberately have no backend', () => {
      const production = read('.github/workflows/cloudflare-production.yml')
      expect(production).toContain('VITE_SUPABASE_URL:')
      expect(production).toContain('VITE_SUPABASE_ANON_KEY:')
      expect(production).toContain('verify:deploy-env')
      expect(production).toContain("REQUIRE_DEPLOY_ENV: '1'")

      const preview = read('.github/workflows/cloudflare-preview.yml')
      expect(preview).toContain("AVENIZE_PREVIEW_NO_BACKEND: '1'")
      expect(preview).not.toContain('VITE_SUPABASE_URL:')
      expect(preview).not.toContain('VITE_SUPABASE_ANON_KEY:')
      expect(preview).toContain('verify:cloudflare-build')
      expect(preview).toContain('--ignore-base-config')
    })

    it('the env preflight fails on missing and on placeholder values', () => {
      const script = read('scripts/verify-deploy-env.mjs')
      expect(script).toContain('REQUIRE_DEPLOY_ENV')
      expect(script).toMatch(/placeholder\.supabase\.co/)
      expect(script).toMatch(/YOUR_|REPLACE_/)
    })

    it('the client env example assigns no server-only secret', () => {
      const example = read('.env.example')
      expect(example).toMatch(/VITE_SUPABASE_ANON_KEY=/)
      // The file legitimately *warns* about the service-role key in a comment,
      // so assert on assignments rather than on the word appearing.
      const assignments = example
        .split('\n')
        .map((line) => line.trim())
        .filter((line) => line && !line.startsWith('#'))
      expect(assignments.filter((line) => /SERVICE_ROLE/i.test(line))).toEqual([])
      expect(assignments.filter((line) => /^VITE_.*SECRET/i.test(line))).toEqual([])
    })
  })

  describe('no duplicate production writers', () => {
    it('only one workflow materializes the native projects', () => {
      expect(existsSync(resolve('.github/workflows/mobile-native.yml'))).toBe(true)
      expect(existsSync(resolve('.github/workflows/mobile-native-bootstrap.yml'))).toBe(false)
    })
  })

  describe('every gate runs on the toolchain that ships', () => {
    // A gate that compiles on a different Node major than the deploy cannot be
    // trusted to predict it. .nvmrc is the single source; a hardcoded literal in
    // a workflow silently becomes the old version the next time it changes.
    it('.nvmrc is the pin and no workflow hardcodes node-version', () => {
      expect(read('.nvmrc').trim()).toMatch(/^\d+\.\d+\.\d+$/)
      const dir = '.github/workflows'
      const offenders: string[] = []
      for (const file of readdirSync(dir).filter((f) => f.endsWith('.yml'))) {
        if (/^\s*node-version:/m.test(read(`${dir}/${file}`))) offenders.push(file)
      }
      expect(offenders).toEqual([])
      // The Cloudflare deploy path must actually consult it.
      expect(read('.github/workflows/cloudflare-production.yml')).toContain("node-version-file: '.nvmrc'")
    })
  })
})
