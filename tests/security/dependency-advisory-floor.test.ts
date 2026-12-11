import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const readJson = (path: string) => JSON.parse(readFileSync(path, 'utf8'))

describe('production dependency advisory floors', () => {
  it('pins DOMPurify above the currently affected release range', () => {
    const manifest = readJson('package.json')
    const lock = readJson('package-lock.json')
    const deno = readJson('deno.lock')

    expect(manifest.overrides?.dompurify).toBe('^3.5.1')
    expect(lock.packages?.['node_modules/dompurify']?.version).toBe('3.5.1')
    expect(deno.npm?.['dompurify@3.5.1']).toBeTruthy()
    expect(deno.npm?.['dompurify@3.4.14']).toBeUndefined()
  })

  it('pins React Router to the first patched v7 release in every lock', () => {
    const manifest = readJson('package.json')
    const lock = readJson('package-lock.json')
    const deno = readJson('deno.lock')

    expect(manifest.dependencies?.['react-router-dom']).toBe('^7.18.5')
    expect(lock.packages?.['node_modules/react-router']?.version).toBe('7.18.5')
    expect(lock.packages?.['node_modules/react-router-dom']?.version).toBe('7.18.5')
    expect(lock.packages?.['node_modules/react-router-dom']?.dependencies?.['react-router']).toBe('7.18.5')
    expect(deno.specifiers?.['npm:react-router-dom@^7.18.5']).toBe('7.18.5_react@19.2.8_react-dom@19.2.8')
    expect(deno.npm?.['react-router@7.18.5_react@19.2.8_react-dom@19.2.8']).toBeTruthy()
    expect(deno.npm?.['react-router-dom@7.18.5_react@19.2.8_react-dom@19.2.8']).toBeTruthy()
  })
})
