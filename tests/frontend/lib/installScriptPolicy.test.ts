import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (file: string) => readFileSync(resolve(file), 'utf8')

describe('dependency install-script policy', () => {
  const manifest = JSON.parse(read('package.json'))
  const lock = JSON.parse(read('package-lock.json'))
  const npmrc = read('.npmrc')

  it('pins the Workers Builds npm version that supports project install-script policy', () => {
    expect(manifest.packageManager).toBe('npm@11.21.2')
  })

  it('fails installation when a dependency install script is not reviewed', () => {
    expect(npmrc).toMatch(/^strict-allow-scripts=true$/m)
    expect(npmrc).not.toMatch(/dangerously-allow-all-scripts\s*=\s*true/i)
  })

  it('covers every install script that can run on the current platform', () => {
    const activeScripts = Object.entries(lock.packages).filter(([packagePath, entry]: [string, any]) => {
      if (!entry.hasInstallScript) return false
      if (entry.os && !entry.os.includes(process.platform)) return false
      if (entry.cpu && !entry.cpu.includes(process.arch)) return false
      return true
    })

    const uncovered = activeScripts.filter(([packagePath, entry]: [string, any]) => {
      const packageName = packagePath.split('node_modules/').pop() || packagePath
      const policy = Object.entries(manifest.allowScripts || {}).find(([key]) =>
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
    })
  })
})
