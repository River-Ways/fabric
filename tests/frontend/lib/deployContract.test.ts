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
  describe('Cloudflare is the legacy current-origin and rollback path', () => {
    it('wrangler routes both production custom domains', () => {
      const wrangler = read('wrangler.jsonc')
      expect(wrangler).toMatch(/"pattern":\s*"avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"pattern":\s*"app\.avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"not_found_handling":\s*"single-page-application"/)
    })

    it('serves nested pre-rendered SEO pages instead of falling back to the SPA shell', () => {
      const worker = read('cloudflare/worker.ts')
      expect(worker).toContain("const STATIC_MARKETING_PREFIXES = ['/answers/', '/alternatives/', '/compare/', '/resources/']")
      expect(worker).toContain('STATIC_MARKETING_PREFIXES.some')
      expect(worker).toContain("if (isStaticPrefix && !isKnownStaticPage) return new Response('Not Found', { status: 404 })")
      expect(worker).toContain("'/alternatives/salesforce'")
      expect(worker).toContain("'/answers/replace-multiple-business-apps'")
      expect(worker).toContain("'/compare/avenize-vs-salesforce'")
      expect(worker).toContain('if (staticPage) return withSecurityHeaders(staticPage, host, url.pathname)')
      expect(worker).not.toContain('if (staticPage?.ok)')
      for (const path of [
        'public/resources/index.html',
        'public/alternatives/zoho/index.html',
        'public/answers/what-is-avenize/index.html',
        'public/compare/avenize-vs-zoho/index.html',
      ]) expect(existsSync(resolve(path)), path).toBe(true)
    })

    it('makes Vercel Preview the default deploy and keeps Cloudflare explicit', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts.deploy).toBe('npm run deploy:vercel:preview')
      expect(pkg.scripts['deploy:preview']).toBe('npm run deploy:vercel:preview')
      expect(pkg.scripts['deploy:vercel:preview']).toContain('vercel@69.11.0')
      expect(pkg.scripts['deploy:vercel:production']).toContain('guarded-vercel-production-deploy.mjs')
      expect(pkg.scripts['deploy:cloudflare']).toContain('wrangler')
      expect(pkg.scripts['deploy:cloudflare:preview']).toContain('wrangler')
    })
  })

  describe('Vercel is the selected target with a guarded Production path', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('git deployments stay disabled and the ignore hook skips', () => {
      expect(vercel.git.deploymentEnabled).toEqual({ main: false })
      expect(vercel.git.deploymentEnabled.main).toBe(false)
      expect(vercel.ignoreCommand).toContain('vercel-ignore-command.mjs')
    })

    it('the ignore hook always exits 0 (fail-closed to skip)', () => {
      expect(read('scripts/vercel-ignore-command.mjs')).toMatch(/process\.exit\(0\)/)
    })

    it('defines Vercel security headers and the Meta Pixel CSP allowlist', () => {
      const globalHeaders = vercel.headers.find((rule) => rule.source === '/(.*)' && !rule.has)?.headers ?? []
      const names = globalHeaders.map((header) => header.key.toLowerCase())
      for (const name of ['strict-transport-security', 'x-content-type-options', 'x-frame-options', 'referrer-policy', 'cross-origin-opener-policy', 'cross-origin-resource-policy', 'permissions-policy', 'content-security-policy']) {
        expect(names).toContain(name)
      }
      const csp = globalHeaders.find((header) => header.key.toLowerCase() === 'content-security-policy')?.value ?? ''
      expect(csp).toContain('https://connect.facebook.net')
      expect(csp).toContain('https://www.googletagmanager.com')
      expect(csp).not.toMatch(/script-src[^;]*unsafe-inline/)
    })

    it('keeps the app host private/noindex and Preview deployments noindex', () => {
      const appRule = vercel.headers.find((rule) => rule.has?.some((condition) => condition.type === 'host' && condition.value === 'app.avenize.com'))
      expect(appRule?.headers).toEqual(expect.arrayContaining([
        expect.objectContaining({ key: 'X-Robots-Tag', value: 'noindex, nofollow' }),
        expect.objectContaining({ key: 'Cache-Control', value: 'private, no-cache, no-store, must-revalidate' }),
        expect.objectContaining({ key: 'Cross-Origin-Resource-Policy', value: 'same-origin' }),
      ]))
      const previewRule = vercel.headers.find((rule) => rule.has?.some((condition) => condition.type === 'host' && String(condition.value).includes('vercel')) && rule.headers?.some((header) => header.key === 'X-Robots-Tag' && header.value.includes('noindex')))
      expect(previewRule?.headers).toEqual(expect.arrayContaining([
        expect.objectContaining({ key: 'X-Robots-Tag', value: 'noindex, nofollow' }),
      ]))
    })

    it('routes Preview root to marketing, app routes to SPA and payment returns to Subscription', () => {
      expect(vercel.rewrites).toEqual(expect.arrayContaining([
        expect.objectContaining({ source: '/', destination: '/marketing/index.html', has: expect.arrayContaining([expect.objectContaining({ type: 'host', value: 'avenize.com' })]) }),
        expect.objectContaining({ source: '/', destination: '/marketing/index.html', has: expect.arrayContaining([expect.objectContaining({ type: 'host', value: expect.stringContaining('vercel') })]) }),
        expect.objectContaining({ source: '/(.*)', destination: '/index.html', has: expect.arrayContaining([expect.objectContaining({ type: 'host', value: 'app.avenize.com' })]) }),
      ]))
      expect(vercel.redirects.some((rule) => rule.destination === 'https://app.avenize.com/app/subscription' && rule.has?.some((condition) => condition.type === 'query' && ['reference', 'trxref'].includes(condition.key)))).toBe(true)
    })

    it('guards Production promotion behind exact Preview, evidence, clean main and approved SHA', () => {
      const guard = read('scripts/guarded-vercel-production-deploy.mjs')
      for (const token of [
        "AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1'",
        "AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS'",
        "AVENIZE_RELEASE_CERTIFICATION !== 'PASS'",
        "AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS'",
        'AVENIZE_APPROVED_RELEASE_SHA',
        "branch.stdout.trim() !== 'main'",
        "status.stdout.trim() !== ''",
        'head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()',
        'if (process.env.CI)',
      ]) expect(guard).toContain(token)
    })

    it('installs a live Preview probe for routing, headers, payment returns and 404 behavior', () => {
      expect(read('scripts/verify-vercel-preview.mjs')).toContain('VERCEL_PREVIEW_URL')
      expect(read('package.json')).toContain('verify:vercel-preview')
      expect(read('scripts/verify-vercel-build.mjs')).toContain('connect.facebook.net')
    })

    it('keeps Meta Pixel permitted in the legacy Cloudflare rollback CSP', () => {
      expect(read('cloudflare/worker.ts')).toContain('https://connect.facebook.net')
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
      expect(lib).toMatch(/VITE_SUPABASE_PUBLISHABLE_KEY.*legacy VITE_SUPABASE_ANON_KEY.*was not set at build time/)
    })

    it('web and native share one implementation of that check', () => {
      const native = read('scripts/verify-native-bundle-env.mjs')
      expect(native).toContain("from './lib/bundle-env.mjs'")
    })

    it('keeps legacy Cloudflare Preview manual-only and guarded', () => {
      const workflow = read('.github/workflows/cloudflare-preview.yml')
      expect(workflow).toContain('workflow_dispatch:')
      expect(workflow).not.toContain('pull_request:')
      expect(workflow).toContain("inputs.confirm == 'PREVIEW'")
      expect(workflow).toContain("inputs.confirm == 'DELETE'")
      expect(workflow).toContain('verify:cloudflare-build')
      expect(workflow).toContain('wrangler.preview.jsonc')
      expect(read('.github/workflows/cloudflare-production.yml')).toContain('deploy:cloudflare')
    })
  })

  describe('build-time environment contract', () => {
    it('a deploy supplies the Supabase configuration to the build', () => {
      for (const wf of [
        '.github/workflows/cloudflare-production.yml',
        '.github/workflows/cloudflare-preview.yml',
      ]) {
        const yml = read(wf)
        expect(yml, wf).toContain('VITE_SUPABASE_URL:')
        // Either the current publishable key or the legacy public anon key is
        // valid during the migration; the deploy preflight rejects missing keys.
        expect(yml, wf).toMatch(/VITE_SUPABASE_PUBLISHABLE_KEY:|VITE_SUPABASE_ANON_KEY:/)
        const buildStep = yml.split('- name: Build')[1]?.split('- name: Verify')[0] ?? ''
        expect(buildStep, wf).toMatch(/VITE_SUPABASE_PUBLISHABLE_KEY:|VITE_SUPABASE_ANON_KEY:/)
        // Preflight fails before the build is paid for.
        expect(yml, wf).toContain('verify:deploy-env')
        expect(yml, wf).toContain("REQUIRE_DEPLOY_ENV: '1'")
      }
    })

    it('browser-only CI builds use non-production Supabase sentinels, never deploy credentials', () => {
      for (const wf of ['.github/workflows/ci.yml', '.github/workflows/launch-performance.yml']) {
        const yml = read(wf)
        expect(yml, wf).toContain('VITE_SUPABASE_URL: https://example.supabase.co')
        expect(yml, wf).toContain('VITE_SUPABASE_ANON_KEY: ci-test-key')
      }
      const cloudflareDeploy = read('.github/workflows/cloudflare-production.yml')
      expect(cloudflareDeploy).toContain('REQUIRE_DEPLOY_ENV: ' + "'1'")
      expect(cloudflareDeploy).toContain('verify:deploy-env')
      const preflight = read('scripts/verify-deploy-env.mjs')
      expect(preflight).toContain('placeholder.supabase.co')
      expect(preflight).toContain('isPublishableAnonKey')
    })

    it('the env preflight fails on missing and on placeholder values', () => {
      const script = read('scripts/verify-deploy-env.mjs')
      expect(script).toContain('REQUIRE_DEPLOY_ENV')
      expect(script).toMatch(/placeholder\.supabase\.co/)
      expect(script).toMatch(/YOUR_|REPLACE_/)
    })

    it('the client env example assigns no server-only secret', () => {
      const example = read('.env.example')
      expect(example).toMatch(/VITE_SUPABASE_PUBLISHABLE_KEY=/)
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
