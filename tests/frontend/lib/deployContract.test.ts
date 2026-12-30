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

    it('the deploy script targets Cloudflare, not Vercel', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts['deploy']).toBe('npm run deploy:cloudflare')
      expect(pkg.scripts['deploy:cloudflare']).toContain('wrangler')
      expect(JSON.stringify(pkg.scripts)).not.toMatch(/vercel\s+(deploy|--prod)/)
    })
  })

  describe('Vercel Preview is explicit and cannot auto-promote', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('automatic Git deployments stay disabled while the controlled Preview workflow deploys', () => {
      expect(vercel.git.deploymentEnabled).toBe(false)
      expect(vercel.github.autoAlias).toBe(false)
      const preview = read('.github/workflows/cloudflare-preview.yml')
      expect(preview).toContain('node scripts/vercel/deploy-preview.mjs')
      expect(preview).not.toContain('--prod')
      const deployPreview = read('scripts/vercel/deploy-preview.mjs')
      expect(deployPreview).toContain('/v13/deployments')
      expect(deployPreview).toContain('/v7/deployments')
      expect(deployPreview).toContain("baseline.target === 'production'")
      expect(deployPreview).toContain('No existing Production deployment baseline')
      expect(deployPreview).toContain('gitSource: { type: \'github\', org, repo, ref: branch, sha: commitSha }')
      expect(deployPreview).not.toMatch(/target:\s*['"]production['"]/)
      expect(deployPreview).toContain('deployment.target !== null')
      expect(deployPreview).toContain("replace(/^https?:\\/\\//i, '')")
      expect(deployPreview).toContain("\.vercel\\.app")
      expect(deployPreview).toContain('deployment.projectId !== projectId')
      expect(deployPreview).toContain('!deployedSha || deployedSha.toLowerCase()')
      expect(deployPreview).toContain('AVENIZE_COMMIT_SHA')
      expect(deployPreview).toContain('No paid upgrade or production fallback')
    })

    // The old file declared `Cache-Control: no-store` on every route, which
    // contradicted the Worker's immutable caching for content-hashed assets.
    // The Worker owns headers; a second policy here is a false lead.
    it('declares no caching or security-header policy of its own', () => {
      const raw = read('vercel.json')
      expect(raw).not.toMatch(/"Cache-Control"/i)
      expect(raw).not.toMatch(/"Content-Security-Policy"/i)
      expect(raw).not.toMatch(/"Strict-Transport-Security"/i)
      expect(vercel.headers).toBeUndefined()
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

    it('production and Vercel Preview verify the built artifact before publishing', () => {
      expect(read('.github/workflows/cloudflare-production.yml')).toContain('deploy:cloudflare')
      const preview = read('.github/workflows/cloudflare-preview.yml')
      expect(preview).toContain('node scripts/vercel/deploy-preview.mjs')
      expect(preview).toContain('node scripts/vercel/verify-preview-env.mjs')
      expect(preview).not.toContain('vercel build --target=preview')
      expect(preview).not.toContain('verify:cloudflare-build')
    })
  })

  describe('build-time environment contract', () => {
    it('production injects explicit Supabase config and Preview builds use the isolated Vercel Preview environment', () => {
      const production = read('.github/workflows/cloudflare-production.yml')
      expect(production).toContain('VITE_SUPABASE_URL:')
      expect(production).toContain('VITE_SUPABASE_ANON_KEY:')
      expect(production).toContain('verify:deploy-env')
      expect(production).toContain("REQUIRE_DEPLOY_ENV: '1'")

      const preview = read('.github/workflows/cloudflare-preview.yml')
      expect(preview).toContain('node scripts/vercel/deploy-preview.mjs')
      expect(preview).toContain('node scripts/vercel/verify-preview-env.mjs')
      expect(preview).not.toContain('secrets.PREVIEW_SUPABASE_URL')
      expect(preview).not.toContain('secrets.PREVIEW_SUPABASE_ANON_KEY')
      expect(preview).not.toContain('vercel build --target=preview')

      const performance = read('.github/workflows/launch-performance.yml')
      expect(performance).toContain('environment: preview')
      expect(performance).toContain('secrets.VERCEL_TOKEN')
      expect(performance).toContain('VERCEL_ORG_ID:')
      expect(performance).toContain('VERCEL_PROJECT_ID:')
      expect(performance).toContain('vercel link --yes --project=fabric --scope=apped2')
      expect(performance).toContain('vercel env run --environment=preview')
      expect(performance).not.toContain('secrets.PREVIEW_SUPABASE_URL')
      expect(performance).not.toContain('secrets.PREVIEW_SUPABASE_ANON_KEY')
      expect(performance).toContain('Build non-deployed performance artifact and flamegraph')
      expect(performance).toContain('REQUIRE_DEPLOY_ENV=1')
      expect(performance).not.toContain('vercel env pull')
      expect(performance).not.toContain('vercel env pull')

      const pullPreviewEnv = read('scripts/vercel/pull-preview-env.mjs')
      expect(pullPreviewEnv).toContain("const required = ['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY']")
      expect(pullPreviewEnv).toContain('mode: 0o600')
      expect(pullPreviewEnv).toContain('process.env[name]')
      expect(pullPreviewEnv).not.toContain('api.vercel.com')
      expect(pullPreviewEnv).not.toMatch(/console\.(?:log|error)\([^)]*\$\{(?:value|body)/i)

      const previewMetadata = read('scripts/vercel/verify-preview-env.mjs')
      expect(previewMetadata).toContain("!entry.target.includes('production')")
      expect(previewMetadata).toContain('applicable.length !== 1')
      expect(preview).not.toContain('npm run verify:cloudflare-build')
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
      // Both production and controlled Vercel Preview paths consult the same pin.
      expect(read('.github/workflows/cloudflare-production.yml')).toContain("node-version-file: '.nvmrc'")
      expect(read('.github/workflows/cloudflare-preview.yml')).toContain("node-version-file: '.nvmrc'")
    })
  })
})
