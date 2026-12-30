import { describe, it, expect } from 'vitest'
import { shouldBuildPreview } from '../../../scripts/vercel-ignore-command.mjs'
import { readFileSync, existsSync, readdirSync, mkdtempSync, mkdirSync, writeFileSync, rmSync } from 'node:fs'
import { resolve, join } from 'node:path'
import { tmpdir } from 'node:os'
import { spawnSync } from 'node:child_process'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * The deployment contract.
 *
 * These lock the properties that decide whether a release actually reaches
 * users. Each one corresponds to a defect that was found and fixed, so a
 * regression fails here rather than in production.
 */
describe('deployment contract', () => {
  describe('Cloudflare is the explicit legacy fallback', () => {
    it('retains the existing custom-domain Worker for controlled rollback until Vercel cutover', () => {
      const wrangler = read('wrangler.jsonc')
      expect(wrangler).toMatch(/"pattern":\s*"avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"pattern":\s*"app\.avenize\.com"\s*,\s*"custom_domain":\s*true/)
      expect(wrangler).toMatch(/"not_found_handling":\s*"single-page-application"/)
    })

    it('keeps the legacy Worker static-page manifest internally consistent', () => {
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

    it('keeps Cloudflare explicit and never makes it the default deploy command', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts.deploy).toBe('npm run deploy:vercel:preview')
      expect(pkg.scripts['deploy:preview']).toBe('npm run deploy:vercel:preview')
      expect(pkg.scripts['deploy:cloudflare']).toContain('wrangler')
      expect(pkg.scripts['deploy:cloudflare:preview']).toContain('wrangler')
    })
  })

  describe('Vercel production guard and Preview lane', () => {
    const vercel = JSON.parse(read('vercel.json'))

    it('keeps main disabled and auto-aliasing off while enabling Preview branches', () => {
      expect(vercel.git.deploymentEnabled).toEqual({ main: false })
      expect(vercel.github.autoAlias).toBe(false)
      expect(vercel.rewrites).toEqual([{ source: '/(.*)', destination: '/index.html' }])
      expect(vercel.ignoreCommand).toContain('vercel-ignore-command.mjs')
    })

    it('skips documentation/test-only commits to preserve free Preview build capacity', () => {
      expect(shouldBuildPreview('feature/docs', ['docs/plan.md', 'tests/unit.test.ts', '.github/workflows/ci.yml'])).toBe(false)
      expect(shouldBuildPreview('feature/code', ['src/App.tsx', 'docs/plan.md'])).toBe(true)
      expect(shouldBuildPreview('feature/unknown-history', null)).toBe(true)
      expect(shouldBuildPreview('feature/empty-diff', [])).toBe(false)
      expect(shouldBuildPreview('main', ['src/App.tsx'])).toBe(false)
    })

    it('skips main and unknown Git contexts but permits non-main Preview branches', () => {
      const script = resolve('scripts/vercel-ignore-command.mjs')
      const run = (ref?: string) => {
        const env = { ...process.env }
        delete env.VERCEL_GIT_COMMIT_REF
        if (ref !== undefined) env.VERCEL_GIT_COMMIT_REF = ref
        return spawnSync(process.execPath, [script], { env, encoding: 'utf8' })
      }
      expect(run('feature/auth-recovery').status).toBe(1)
      expect(run('main').status).toBe(0)
      expect(run().status).toBe(0)
    })

    it('makes Vercel Preview the default deploy and keeps Production manual-only', () => {
      const pkg = JSON.parse(read('package.json'))
      expect(pkg.scripts.deploy).toBe('npm run deploy:vercel:preview')
      expect(pkg.scripts['deploy:vercel:preview']).toContain('vercel build')
      expect(pkg.scripts['deploy:vercel:preview']).toContain('vercel deploy --prebuilt')
      expect(pkg.scripts['deploy:vercel:production']).toContain('guarded-vercel-production-deploy.mjs')
      const guard = read('scripts/guarded-vercel-production-deploy.mjs')
      expect(guard).toContain("AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1'")
      expect(guard).toContain("AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS'")
      expect(guard).toContain('AVENIZE_APPROVED_RELEASE_SHA')
      expect(guard).toContain("AVENIZE_RELEASE_CERTIFICATION !== 'PASS'")
      expect(guard).toContain("AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS'")
      expect(guard).toContain("branch.stdout.trim() !== 'main'")
      expect(guard).toContain("status.stdout.trim() !== ''")
      expect(guard).toContain('head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()')
      expect(guard).toContain("if (process.env.CI)")
      expect(guard).toContain("'--prod'")
      expect(vercel.git.deploymentEnabled).toEqual({ main: false })
    })

    it('refuses Production promotion without explicit approval or from a non-main branch', () => {
      const script = resolve('scripts/guarded-vercel-production-deploy.mjs')
      const noApproval = spawnSync(process.execPath, [script], {
        env: { ...process.env, AVENIZE_PRODUCTION_RELEASE_APPROVED: '', AVENIZE_PRODUCTION_EVIDENCE: '' },
        encoding: 'utf8',
      })
      expect(noApproval.status).toBe(1)
      expect(noApproval.stderr).toContain('AVENIZE_PRODUCTION_RELEASE_APPROVED=1')
      const wrongBranch = spawnSync(process.execPath, [script], {
        env: { ...process.env, AVENIZE_PRODUCTION_RELEASE_APPROVED: '1', AVENIZE_VERCEL_PREVIEW_EVIDENCE: 'PASS', AVENIZE_RELEASE_CERTIFICATION: 'PASS', AVENIZE_SECURITY_HEADERS_EVIDENCE: 'PASS', AVENIZE_APPROVED_RELEASE_SHA: '0000000000000000000000000000000000000000', CI: '' },
        encoding: 'utf8',
      })
      expect(wrongBranch.status).toBe(1)
      expect(wrongBranch.stderr).toContain('checked-out Git branch must be exactly main')
    })

    it('preflights Supabase and verifies the Ads bundle before a Preview is accepted', () => {
      expect(vercel.buildCommand).toContain('REQUIRE_DEPLOY_ENV=1 npm run verify:deploy-env')
      expect(vercel.buildCommand).toContain('npm run build')
      expect(vercel.buildCommand).toContain('npm run verify:vercel-build')
    })

    // The Worker owns caching and security headers; a second policy here would conflict.
    it('declares no caching or security-header policy of its own', () => {
      const raw = read('vercel.json')
      expect(raw).not.toMatch(/"Cache-Control"/i)
      expect(raw).not.toMatch(/"Content-Security-Policy"/i)
      expect(raw).not.toMatch(/"Strict-Transport-Security"/i)
      expect(vercel.headers).toBeUndefined()
    })
  })

  describe('Vercel Preview artifact integrity', () => {
    const pixelId = '1406504881658302'
    const validBundle = `const url="https://kgsgqvatyleetyquffya.supabase.co"; const key="sb_publishable_123456789012"; const pixel="${pixelId}";`

    const runVerifier = (bundle: string, id = pixelId) => {
      const root = mkdtempSync(join(tmpdir(), 'avenize-vercel-artifact-'))
      const assets = join(root, 'assets')
      mkdirSync(assets, { recursive: true })
      writeFileSync(join(assets, 'main.js'), bundle)
      try {
        return spawnSync(process.execPath, [resolve('scripts/verify-vercel-build.mjs')], {
          env: { ...process.env, VERCEL_ASSETS_DIR: assets, VITE_META_PIXEL_ID: id },
          encoding: 'utf8',
        })
      } finally {
        rmSync(root, { recursive: true, force: true })
      }
    }

    it('accepts one real Supabase project, a publishable key and the configured Pixel ID', () => {
      expect(runVerifier(validBundle).status).toBe(0)
    })

    it('rejects the placeholder Supabase endpoint', () => {
      const invalid = validBundle.replace('https://kgsgqvatyleetyquffya.supabase.co', 'https://placeholder.supabase.co')
      expect(runVerifier(invalid).status).toBe(1)
    })

    it('rejects a Pixel ID that was not embedded in the artifact', () => {
      expect(runVerifier(validBundle.replace(pixelId, '9999999999999999')).status).toBe(1)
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

    it('recognizes both Supabase publishable keys and legacy JWT anon keys', () => {
      const lib = read('scripts/lib/bundle-env.mjs')
      expect(lib).toMatch(/sb_\(\?:publishable\|anon\)/)
      expect(lib).toMatch(/eyJ\[A-Za-z0-9_-\]/)
    })

    it('web and native share one implementation of that check', () => {
      const native = read('scripts/verify-native-bundle-env.mjs')
      expect(native).toContain("from './lib/bundle-env.mjs'")
    })

    it('legacy Cloudflare workflows remain explicit and retain their artifact verifier', () => {
      expect(read('.github/workflows/cloudflare-production.yml')).toContain('deploy:cloudflare')
      expect(read('.github/workflows/cloudflare-preview.yml')).toContain('verify:cloudflare-build')
      expect(JSON.parse(read('package.json')).scripts.deploy).toBe('npm run deploy:vercel:preview')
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

    it('isolates pull-request previews from the production Supabase project', () => {
      const workflow = read('.github/workflows/cloudflare-preview.yml')
      const script = read('scripts/verify-deploy-env.mjs')
      expect(workflow).toContain("REQUIRE_PREVIEW_ISOLATION: '1'")
      expect(workflow).toContain('PREVIEW_SUPABASE_PROJECT_REF:')
      expect(workflow).toContain('PRODUCTION_SUPABASE_PROJECT_REF:')
      expect(workflow).toContain('secrets.PREVIEW_SUPABASE_URL')
      expect(workflow).toContain('secrets.PREVIEW_SUPABASE_ANON_KEY')
      expect(workflow).not.toContain('secrets.VITE_SUPABASE_URL')
      expect(workflow).not.toContain('secrets.VITE_SUPABASE_ANON_KEY')
      expect(script).toContain('PREVIEW_SUPABASE_PROJECT_REF')
      expect(script).toContain('Preview and production Supabase project refs must be different')
    })

    it('never rewrites migration history during normal contract generation', () => {
      const generator = read('scripts/generate_contract_manifest.py')
      const workflow = read('.github/workflows/schema-drift.yml')
      expect(generator).toContain('Normal contract generation must never rewrite an existing migration')
      expect(generator).not.toContain('20261228210000_contract_integrity_seed_refresh.sql')
      expect(workflow).not.toContain('20261228210000_contract_integrity_seed_refresh.sql')
      expect(workflow).toContain('supabase/constitution/schema-manifest.json')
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
      // The legacy Cloudflare workflow remains pinned to the shared toolchain.
      expect(read('.github/workflows/cloudflare-production.yml')).toContain("node-version-file: '.nvmrc'")
      // Vercel uses the repository build command and the Vercel project's configured Node runtime.
      expect(JSON.parse(read('vercel.json')).buildCommand).toContain('npm run build')
    })
  })
})
