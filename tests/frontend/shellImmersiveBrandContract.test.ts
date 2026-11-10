import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize app-shell brand continuity', () => {
  const shell = read('src/components/Shell.tsx')
  const styles = read('src/styles/avenize-design-constitution.css')

  it('uses the liquid Avenize mark only when workspace branding is not supplied', () => {
    expect(shell).toContain('mountAvenizeLiquidMark')
    expect(shell).toContain('!branding.logo_url')
    expect(shell).toContain('role="img" aria-label="Avenize"')
    expect(shell).toContain('branding.logo_url ? <img')
  })

  it('uses selective glass on navigation surfaces with accessible fallbacks', () => {
    expect(styles).toContain('Selective liquid hierarchy')
    expect(styles).toContain('backdrop-filter: blur(16px)')
    expect(styles).toContain('@media (prefers-reduced-transparency: reduce)')
    expect(styles).toContain('@media (forced-colors: active)')
  })
})
