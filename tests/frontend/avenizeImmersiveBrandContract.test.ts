import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize immersive identity contract', () => {
  const landing = read('src/pages/LandingCanonical.tsx')
  const shader = read('src/components/AvenizeShaderField.tsx')
  const liquidMark = read('src/components/AvenizeLiquidMark.tsx')
  const styles = read('src/styles/avenize-homepage-excellence.css')

  it('mounts the GPU atmosphere without replacing semantic landing content', () => {
    expect(landing).toContain('<AvenizeShaderField />')
    expect(landing).toContain('Your business is connected.')
    expect(landing).toContain('to="/signup"')
    expect(shader).toContain('aria-hidden="true"')
    expect(shader).toContain('data-testid="avenize-shader-field"')
  })

  it('uses a real fragment shader with pointer response and a bounded render loop', () => {
    expect(shader).toContain('precision highp float')
    expect(shader).toContain('u_pointer')
    expect(shader).toContain('requestAnimationFrame')
    expect(shader).toContain('IntersectionObserver')
    expect(shader).toContain('ResizeObserver')
    expect(shader).toContain('powerPreference: \'low-power\'')
    expect(shader).toContain('window.cancelAnimationFrame(frame)')
  })

  it('provides a static, accessible path when motion is reduced or WebGL is unavailable', () => {
    expect(shader).toContain('prefers-reduced-motion: reduce')
    expect(shader).toContain("canvas.dataset.shaderFallback = 'true'")
    expect(styles).toContain('@media(prefers-reduced-motion:reduce)')
    expect(styles).toContain('.av-home-excellence .av-shader-field')
  })

  it('preserves the canonical Avenize mark geometry while adding restrained liquid motion', () => {
    expect(landing).toContain('<AvenizeLiquidMark size={23} />')
    expect(liquidMark).toContain('<AvenizeMark size={size} variant="mono" />')
    expect(liquidMark).toContain('feDisplacementMap')
    expect(styles).toContain('.av-liquid-mark')
  })

  it('keeps the effect isolated to the public marketing hero', () => {
    expect(styles).toContain('.av-home-excellence .av-home-hero')
    expect(styles).toContain('@media(max-width:767px)')
    expect(styles).toContain('prefers-reduced-motion:reduce')
  })
})
