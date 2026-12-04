import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { spawnSync } from 'node:child_process'

const gatePath = fileURLToPath(new URL('../../scripts/security/replication-surface-gate.mjs', import.meta.url))
const ignoreRules = [
  '.env',
  '.env.*',
  '!.env.example',
  '!.env.*.example',
  '*.pem',
  '*.key',
  '*.p12',
  '*.pfx',
  '*.jks',
  '*.crt',
  '*.cer',
  '*.der',
].join('\n')

function fixture() {
  const root = mkdtempSync(join(tmpdir(), 'avenize-public-surface-'))
  mkdirSync(join(root, 'public'), { recursive: true })
  writeFileSync(join(root, 'vite.config.ts'), 'export default { build: { sourcemap: false } }\n')
  writeFileSync(join(root, '.gitignore'), ignoreRules + '\n')
  writeFileSync(join(root, 'public', 'index.html'), '<!doctype html><title>Avenize</title>\n')
  return root
}

function run(root: string, mode: '--source-only' | '--artifacts-only') {
  return spawnSync(process.execPath, [gatePath, mode], { cwd: root, encoding: 'utf8' })
}

describe('pre-Ads public-surface gate', () => {
  it('passes a clean source public surface with explicit source-map and ignore protections', () => {
    const root = fixture()
    try {
      const result = run(root, '--source-only')
      expect(result.status).toBe(0)
      expect(result.stdout).toContain('PASS (source)')
    } finally {
      rmSync(root, { recursive: true, force: true })
    }
  })

  it('fails when production source maps are enabled in Vite configuration', () => {
    const root = fixture()
    try {
      writeFileSync(join(root, 'vite.config.ts'), 'export default { build: { sourcemap: true } }\\n')
      const result = run(root, '--source-only')
      expect(result.status).toBe(1)
      expect(result.stderr).toContain('Vite must explicitly disable production source maps')
    } finally {
      rmSync(root, { recursive: true, force: true })
    }
  })

  it('fails when an environment file is placed in public assets', () => {
    const root = fixture()
    try {
      writeFileSync(join(root, 'public', '.env.production'), 'PRIVATE_VALUE=not-a-real-secret\n')
      const result = run(root, '--source-only')
      expect(result.status).toBe(1)
      expect(result.stderr).toContain('prohibited public artifact path')
    } finally {
      rmSync(root, { recursive: true, force: true })
    }
  })

  it('fails when private certificate material is placed in public assets', () => {
    const root = fixture()
    try {
      writeFileSync(join(root, 'public', 'signing.crt'), 'certificate-placeholder')
      const result = run(root, '--source-only')
      expect(result.status).toBe(1)
      expect(result.stderr).toContain('prohibited public artifact path')
    } finally {
      rmSync(root, { recursive: true, force: true })
    }
  })

  it('rejects exposed source maps but allows dangling vendor references', () => {
    const root = fixture()
    try {
      mkdirSync(join(root, 'dist'), { recursive: true })
      writeFileSync(join(root, 'dist', 'index.html'), '<!doctype html><script src="/assets/app.js"></script>')
      writeFileSync(join(root, 'dist', 'assets-app.js'), 'console.log("public app")')
      const clean = run(root, '--artifacts-only')
      expect(clean.status).toBe(0)
      expect(clean.stdout).toContain('PASS (artifacts)')

      writeFileSync(join(root, 'dist', 'assets-app.js'), '//# sourceMappingURL=worker.min.js.map')
      const danglingReference = run(root, '--artifacts-only')
      expect(danglingReference.status).toBe(0)

      writeFileSync(join(root, 'dist', 'assets-app.js.map'), '{"version":3,"sources":[],"mappings":""}')
      const exposedMap = run(root, '--artifacts-only')
      expect(exposedMap.status).toBe(1)
      expect(exposedMap.stderr).toContain('prohibited public artifact path')

      rmSync(join(root, 'dist', 'assets-app.js.map'))
      writeFileSync(join(root, 'dist', 'assets-app.js'), '//# sourceMappingURL=https://cdn.example.test/assets-app.js.map')
      const remoteMap = run(root, '--artifacts-only')
      expect(remoteMap.status).toBe(1)
      expect(remoteMap.stderr).toContain('source map reference')

      writeFileSync(join(root, 'dist', 'assets-app.js'), '//# sourceMappingURL=data:application/json;base64,eyJ2ZXJzaW9uIjozfQ==')
      const inlineMap = run(root, '--artifacts-only')
      expect(inlineMap.status).toBe(1)
      expect(inlineMap.stderr).toContain('source map reference')
    } finally {
      rmSync(root, { recursive: true, force: true })
    }
  })
})
