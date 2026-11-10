import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize app-shell brand continuity', () => {
  const shell = read('src/components/Shell.tsx')
  const styles = read('src/styles/avenize-design-constitution.css')
  const settings = read('src/pages/Settings.tsx')

  it('uses the liquid Avenize mark only when workspace branding is not supplied', () => {
    expect(shell).toContain('mountAvenizeLiquidMark')
    expect(shell).toContain('!branding.logo_url')
    expect(shell).toContain('role="img" aria-label="Avenize"')
    expect(shell).toContain('branding.logo_url ? <img')
  })

  it('keeps settings labels, supporting text and controls on workspace theme tokens', () => {
    expect(settings).toContain('text-[var(--av-text-muted)]')
    expect(settings).toContain('bg-[var(--av-surface-2)]')
    expect(settings).toContain('text-[var(--av-text)] px-3 py-2')
    expect(settings).not.toContain('bg-black/[0.05]')
  })

  it('keeps the Projects workspace on shared surface, text and border tokens', () => {
    const projects = read('src/pages/ProjectsNigeria.tsx')
    expect(projects).toContain('bg-[var(--av-surface-elevated)]')
    expect(projects).toContain('text-[var(--av-text)]')
    expect(projects).toContain('border-[var(--av-border)]')
    expect(projects).not.toContain('bg-white')
    expect(projects).not.toContain('text-black')
    expect(projects).not.toContain('border-black')
  })

  it('keeps Finance cards and form borders on the workspace border token', () => {
    const finance = read('src/pages/FinanceCenter.tsx')
    expect(finance).toContain('border-[var(--av-border)]')
    expect(finance).not.toContain('border-black')
  })

  it('uses selective glass on navigation surfaces with accessible fallbacks', () => {
    expect(styles).toContain('Selective liquid hierarchy')
    expect(styles).toContain('backdrop-filter: blur(16px)')
    expect(styles).toContain('@media (prefers-reduced-transparency: reduce)')
    expect(styles).toContain('@media (forced-colors: active)')
  })
})
