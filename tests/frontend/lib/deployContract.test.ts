import { describe, it, expect } from 'vitest'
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
  describe('Cloudflare is the controlled fallback path', () => {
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

    it('guards direct deploys and requires main plus PROMOTE for Cloudflare production', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts['deploy']).toBe('node scripts/deploy-guard.mjs')
      expect(pkg.scripts['deploy:cloudflare']).toBe('node scripts/deploy-cloudflare-guard.mjs')
      expect(read('scripts/deploy-guard.mjs')).toContain('cloudflare-production.yml')
      const guard = read('scripts/deploy-cloudflare-guard.mjs')
      expect(guard).toContain("process.env.GITHUB_REF")
      expect(guard).toContain("process.env.CLOUDFLARE_PRODUCTION_CONFIRM")
      expect(guard).toContain("'PROMOTE'")
      expect(guard).toContain('wrangler@4.133.0')
      const workflow = read('.github/workflows/cloudflare-production.yml')
      expect(workflow).toContain("github.ref == 'refs/heads/main'")
      expect(workflow).toContain("inputs.confirm == 'PROMOTE'")
      expect(workflow).toContain('CLOUDFLARE_PRODUCTION_CONFIRM:')
    })
  })

  describe('Vercel is the intended production path (Preview-only until certification)', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('keeps Production disabled and allowlists only the canonical integration Preview', () => {
      expect(vercel.git.deploymentEnabled.main).toBe(false)
      expect(vercel.git.deploymentEnabled['release/*']).toBe(false)
      expect(vercel.git.deploymentEnabled['hotfix/*']).toBe(false)
      expect(vercel.git.deploymentEnabled['*']).toBe(false)
      expect(vercel.git.deploymentEnabled['feat/avenize-growth-referral-implementation-20261225']).toBe(true)
      expect(vercel.framework).toBe('vite')
      expect(vercel.installCommand).toBe('npm ci')
      expect(vercel.buildCommand).toBe('npm run build')
      expect(vercel.outputDirectory).toBe('dist')
      expect(vercel.ignoreCommand).toBeUndefined()
    })

    it('routes apex homepage to the marketing shell and app host to the SPA', () => {
      expect(vercel.rewrites).toContainEqual(expect.objectContaining({
        source: '/', destination: '/marketing/index.html',
        has: [expect.objectContaining({ type: 'host', value: 'avenize.com' })],
      }))
      expect(vercel.rewrites).toContainEqual(expect.objectContaining({
        source: '/(.*)', destination: '/index.html',
        has: [expect.objectContaining({ type: 'host', value: 'app.avenize.com' })],
      }))
    })

    it('routes first-party measurement through the privacy-safe Vercel API and retains the Cloudflare fallback', () => {
      expect(vercel.rewrites).toContainEqual(expect.objectContaining({ source: '/metrics/(.*)', destination: '/api/metrics?path=/metrics/$1' }))
      const handler = read('api/metrics.js')
      const worker = read('cloudflare/worker.ts')
      const gateway = read('cloudflare/metricsGateway.ts')
      const privacy = read('api/lib/measurementPrivacy.js')
      expect(handler).toContain('buildGatewayTarget')
      expect(handler).toContain('sanitizeMeasurementBody')
      expect(handler).toContain("['accept', 'content-type', 'user-agent']")
      expect(worker).toContain('handleMetricsGateway')
      expect(gateway).toContain('buildGatewayTarget')
      expect(gateway).toContain('sanitizeMeasurementBody')
      expect(gateway).toContain('X-Gtg-Implementation')
      expect(privacy).toContain("new URL(targetPath, 'https://fps.goog')")
      expect(privacy).toContain('DIRECT_IDENTITY_PARAM')
    })

    it('sets independent preview security headers and permits the consent-gated Meta script', () => {
      const headers = vercel.headers.flatMap((entry: { headers: Array<{key:string;value:string}> }) => entry.headers)
      const values = new Map(headers.map((header: {key:string;value:string}) => [header.key, header.value]))
      expect(values.get('Strict-Transport-Security')).toContain('max-age=63072000')
      expect(values.get('X-Content-Type-Options')).toBe('nosniff')
      expect(values.get('X-Frame-Options')).toBe('DENY')
      expect(values.get('Content-Security-Policy')).toContain('https://connect.facebook.net')
    })

    it('keeps hashed assets immutable and app routes private and noindex', () => {
      expect(vercel.headers).toContainEqual(expect.objectContaining({
        source: '/assets/(.*)',
        headers: expect.arrayContaining([expect.objectContaining({ key: 'Cache-Control', value: expect.stringContaining('immutable') })]),
      }))
      expect(vercel.headers).toContainEqual(expect.objectContaining({
        source: '/app(.*)',
        headers: expect.arrayContaining([expect.objectContaining({ key: 'X-Robots-Tag', value: 'noindex, nofollow' })]),
      }))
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
    it('a deploy supplies the Supabase configuration to the build', () => {
      // Public client values are versioned in .env.production (Vite inlines
      // them at build). verify:deploy-env reads them there and fails the run
      // when they are absent, so the bundle cannot silently fall back to a
      // placeholder project.
      const productionEnv = read('.env.production')
      expect(productionEnv).toMatch(/^VITE_SUPABASE_URL=/m)
      expect(productionEnv).toMatch(/^VITE_SUPABASE_ANON_KEY=/m)
      for (const wf of [
        '.github/workflows/cloudflare-production.yml',
        '.github/workflows/cloudflare-preview.yml',
      ]) {
        const yml = read(wf)
        // Preflight fails before the build is paid for.
        expect(yml, wf).toContain('verify:deploy-env')
        expect(yml, wf).toContain("REQUIRE_DEPLOY_ENV: '1'")
      }
    })

    it('the env preflight fails on missing and on placeholder values', () => {
      const script = read('scripts/verify-deploy-env.mjs')
      expect(script).toContain('REQUIRE_DEPLOY_ENV')
      expect(script).toContain("process.env.VERCEL === '1'")
      expect(script).toContain("envValue('VITE_META_PIXEL_ID')")
      expect(script).toContain('numeric Meta Pixel ID')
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

  describe('Vercel preview artifact acceptance', () => {
    it('the build runs a Vercel preview-only post-build Supabase artifact verifier', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts.build).toContain('verify-vercel-artifact.mjs')
      const verifier = read('scripts/verify-vercel-artifact.mjs')
      expect(verifier).toContain("process.env.VERCEL !== '1'")
      expect(verifier).toContain('placeholderRefs')
      expect(verifier).toContain('bundleProblems')
      expect(verifier).toContain('dist/marketing/index.html')
      const deployEnv = read('scripts/verify-deploy-env.mjs')
      expect(deployEnv).toContain('REQUIRE_ADS')
      expect(deployEnv).toContain('VITE_META_PIXEL_ID')
      expect(verifier).toContain('includes(pixelId)')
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
