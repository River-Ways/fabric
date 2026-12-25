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
    it('wrangler binds both production hostnames to existing Worker Routes and keeps previews private', () => {
      const wrangler = read('wrangler.jsonc')
      expect(wrangler).toMatch(/"pattern":\s*"avenize\.com\/\*"\s*,\s*"zone_name":\s*"avenize\.com"/)
      expect(wrangler).toMatch(/"pattern":\s*"app\.avenize\.com\/\*"\s*,\s*"zone_name":\s*"avenize\.com"/)
      expect(wrangler).toMatch(/"not_found_handling":\s*"single-page-application"/)
      expect(wrangler).toMatch(/"preview_urls":\s*false/)
      expect(wrangler).toMatch(/"previews":\s*\{\s*\}/)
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

  describe('CircleCI is the controlled production release path', () => {
    it('requires a human approval on main before production deployment', () => {
      const circleci = read('.circleci/config.yml')
      expect(circleci).toContain('fabric-release:')
      expect(circleci).toContain('type: approval')
      expect(circleci).toContain('only: main')
      expect(circleci).toContain('context: avenize-production')
    })

    it('checks the live Cloudflare routing target before running Wrangler deploy', () => {
      const circleci = read('.circleci/config.yml')
      expect(circleci).toContain('command: npm run verify:cloudflare-target')
      expect(circleci.indexOf('command: npm run verify:cloudflare-target'))
        .toBeLessThan(circleci.indexOf('npm run deploy:cloudflare'))
      expect(read('scripts/verify-cloudflare-target.mjs')).toContain('does not target Worker')
      expect(read('.github/workflows/cloudflare-production.yml')).toContain('verify:cloudflare-target')
    })

    it('uses the exact repository Node pin for verification and deployment', () => {
      const nodePin = read('.nvmrc').trim()
      const circleci = read('.circleci/config.yml')
      expect(circleci).toContain(`cimg/node:${nodePin}`)
    })

    it('stamps the Cloudflare build with the exact CircleCI commit', () => {
      const circleci = read('.circleci/config.yml')
      expect(circleci).toContain('VITE_GIT_SHA="$CIRCLE_SHA1"')
      expect(circleci).toContain('WORKERS_CI_COMMIT_SHA="$CIRCLE_SHA1"')
    })
  })

  describe('launch security certification remains operator-invoked', () => {
    it('keeps the unresolved 20-point evidence audit out of routine PR checks', () => {
      expect(read('.github/workflows/security-launch.yml'))
        .toContain("if: github.event_name == 'workflow_dispatch'")
    })
  })

  describe('production-only security evidence does not block ordinary PR verification', () => {
    it('runs the unresolved launch audit only on explicit certification', () => {
      expect(read('.github/workflows/security-battery.yml'))
        .toContain("if: github.event_name == 'workflow_dispatch'")
    })

    it('runs the live production probe only on explicit certification', () => {
      expect(read('.github/workflows/asal5-security.yml'))
        .toContain("if: github.event_name == 'workflow_dispatch'")
    })
  })

  describe('acquisition certification trusts completed CircleCI evidence only', () => {
    it('runs manually against an exact SHA instead of blocking every PR', () => {
      const workflow = read('.github/workflows/acquisition-readiness.yml')
      expect(workflow).toContain('workflow_dispatch:')
      expect(workflow).toContain('target_sha:')
      expect(workflow).not.toContain('pull_request:')
      expect(workflow).not.toContain('workflow_run:')
    })

    it('requires both CircleCI verification jobs for the exact commit', () => {
      const verifier = read('scripts/verify-circleci-status.mjs')
      expect(verifier).toContain('ci/circleci: verify')
      expect(verifier).toContain('ci/circleci: python-contracts')
      expect(read('scripts/ads-readiness-gate.mjs')).toContain('AVENIZE_CIRCLECI_STATUS_SHA')
    })
  })

  describe('Vercel is disabled and cannot contradict the Worker', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('git deployments stay disabled and the ignore hook skips', () => {
      expect(vercel.git.deploymentEnabled).toBe(false)
      expect(vercel.ignoreCommand).toContain('vercel-ignore-command.mjs')
    })

    it('the ignore hook always exits 0 (fail-closed to skip)', () => {
      expect(read('scripts/vercel-ignore-command.mjs')).toMatch(/process\.exit\(0\)/)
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

  describe('release identity is verified end-to-end', () => {
    it('writes and verifies a commit-specific release manifest in the production artifact', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts.build).toContain('write-release-manifest.mjs')
      expect(read('scripts/write-release-manifest.mjs')).toContain('VITE_GIT_SHA')
      expect(read('scripts/verify-cloudflare-build.mjs')).toContain('dist/release.json')
      expect(read('scripts/verify-cloudflare-production.mjs')).toContain('expectedCommit')
      expect(read('.circleci/config.yml')).toContain('WORKERS_CI_COMMIT_SHA="$CIRCLE_SHA1"')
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
      for (const wf of [
        '.github/workflows/cloudflare-production.yml',
        '.github/workflows/cloudflare-preview.yml',
      ]) {
        const yml = read(wf)
        expect(yml, wf).toContain('VITE_SUPABASE_URL:')
        expect(yml, wf).toContain('VITE_SUPABASE_ANON_KEY:')
        // Preflight fails before the build is paid for.
        expect(yml, wf).toContain('verify:deploy-env')
        expect(yml, wf).toContain("REQUIRE_DEPLOY_ENV: '1'")
      }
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
