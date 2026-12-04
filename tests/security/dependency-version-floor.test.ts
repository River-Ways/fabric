import { readFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'

const repositoryRoot = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
const manifest = JSON.parse(readFileSync(resolve(repositoryRoot, 'package.json'), 'utf8'))
const lock = JSON.parse(readFileSync(resolve(repositoryRoot, 'package-lock.json'), 'utf8'))

describe('security dependency version floors', () => {
  it('keeps transitive DOMPurify above the current advisory floor', () => {
    expect(manifest.overrides?.dompurify).toBe('^3.5.0')
    expect(lock.packages['node_modules/dompurify']?.version).toBe('3.5.0')
  })

  it('keeps React Router and React Router DOM on the patched release', () => {
    expect(manifest.dependencies?.['react-router-dom']).toBe('^7.18.7')
    expect(lock.packages['node_modules/react-router']?.version).toBe('7.18.7')
    expect(lock.packages['node_modules/react-router-dom']?.version).toBe('7.18.7')
    expect(lock.packages['node_modules/react-router-dom']?.dependencies?.['react-router']).toBe('7.18.7')
  })

  it('keeps cross-spawn on the security-updated lockfile release', () => {
    expect(lock.packages['node_modules/cross-spawn']?.version).toBe('7.1.2')
  })
})
