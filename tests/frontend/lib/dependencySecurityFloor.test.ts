import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

describe('production dependency security floors', () => {
  it('locks DOMPurify and React Router to patched compatible releases', () => {
    const lock = JSON.parse(
      readFileSync(resolve(process.cwd(), 'package-lock.json'), 'utf8'),
    ) as {
      packages: Record<string, { version?: string; dependencies?: Record<string, string> }>
    }

    expect(lock.packages['node_modules/dompurify']?.version).toBe('3.5.2')
    expect(lock.packages['node_modules/react-router']?.version).toBe('7.18.8')
    expect(lock.packages['node_modules/react-router-dom']?.version).toBe('7.18.8')
    expect(lock.packages['']?.dependencies?.['react-router-dom']).toBe('^7.18.8')
  })
})
