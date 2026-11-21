import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

type LockEntry = {
  version?: string
  hasInstallScript?: boolean
}

type LockFile = {
  packages: Record<string, LockEntry>
}

type PackageManifest = {
  packageManager: string
  engines?: { npm?: string }
  scripts: Record<string, string>
  allowScripts: Record<string, boolean>
}

const read = (file: string) => readFileSync(resolve(file), 'utf8')

describe('dependency install-script policy', () => {
  const manifest = JSON.parse(read('package.json')) as PackageManifest
  const lock = JSON.parse(read('package-lock.json')) as LockFile
  const npmrc = read('.npmrc')

  it('pins the Workers Builds npm version that supports project install-script policy', () => {
    expect(manifest.packageManager).toBe('npm@11.21.2')
    expect(manifest.engines?.npm).toBe('>=11.18.0 <12')
    expect(manifest.scripts['ci:install']).toContain('npm@11.21.2 ci')
    expect(manifest.scripts['ci:install:ignore-scripts']).toContain('--ignore-scripts')
    expect(manifest.scripts['ci:lockfile:check']).toContain('npm@11.21.2 install')
  })

  it('fails installation when a dependency install script is not reviewed', () => {
    expect(npmrc).toMatch(/^strict-allow-scripts=true$/m)
    expect(npmrc).toMatch(/^engine-strict=true$/m)
    expect(npmrc).not.toMatch(/dangerously-allow-all-scripts\s*=\s*true/i)
  })

  it('covers every install script in the lockfile, including optional platform packages', () => {
    // fsevents is optional and macOS-only, but its published install hook is explicitly denied.
    const activeScripts = Object.entries(lock.packages).filter(([, entry]) => entry.hasInstallScript)

    const uncovered = activeScripts.filter(([packagePath, entry]) => {
      const packageName = packagePath.split('node_modules/').pop() || packagePath
      const policy = Object.entries(manifest.allowScripts).find(([key]) =>
        key === packageName || key.startsWith(`${packageName}@`),
      )
      if (!policy) return true

      const [key] = policy
      const pinnedVersion = key === packageName ? null : key.slice(packageName.length + 1)
      return pinnedVersion !== null && pinnedVersion !== entry.version
    })

    expect(uncovered.map(([packagePath]) => packagePath)).toEqual([])
    expect(manifest.allowScripts).toMatchObject({
      'esbuild@0.27.0': true,
      'core-js': false,
      'tesseract.js': false,
      'fsevents': false,
    })
  })
})
