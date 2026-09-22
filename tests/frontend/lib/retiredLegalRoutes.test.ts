import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'

/**
 * The legal routes moved to /legal/*. A link left pointing at the old
 * /terms, /privacy or /cookies path is a dead end, and a CSS selector written
 * against the old href silently stops applying — the legal links lose their
 * accessibility contract without anything failing.
 *
 * This scans the source tree rather than asserting on a hand-listed set of
 * files, so a new page cannot reintroduce the old paths.
 */
const SRC = join(process.cwd(), 'src')

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap(entry => {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) return walk(full)
    return /\.(tsx?|css)$/.test(full) ? [full] : []
  })
}

const RETIRED = ['/terms', '/privacy', '/cookies']

describe('retired legal routes', () => {
  it('are not referenced as link targets anywhere in the source tree', () => {
    const offenders: string[] = []
    for (const file of walk(SRC)) {
      const text = readFileSync(file, 'utf8')
      for (const path of RETIRED) {
        // Match the exact path as a link target or selector, but not a longer
        // path that merely starts the same way (e.g. /legal/terms).
        const pattern = new RegExp(`(to|href)=["']${path}["']|href="${path}"`, 'g')
        if (pattern.test(text)) offenders.push(`${file}: ${path}`)
      }
    }
    expect(offenders, `retired legal paths still referenced:\n${offenders.join('\n')}`).toEqual([])
  })

  it('are still redirected so existing bookmarks keep working', () => {
    const app = readFileSync(join(SRC, 'App.tsx'), 'utf8')
    for (const path of RETIRED) {
      expect(app, `${path} redirect must exist`).toContain(`path="${path}"`)
    }
  })

  it('keeps the legal link accessibility contract on the canonical path', () => {
    const css = readFileSync(join(SRC, 'styles/accessibility-overrides.css'), 'utf8')
    expect(css).toContain('a[href^="/legal/"]')
    // The selector must not be pinned to a path that no longer exists.
    for (const path of RETIRED) {
      expect(css).not.toContain(`a[href="${path}"]`)
    }
  })
})

describe('legal cross-references', () => {
  const content = readFileSync(join(SRC, 'lib/legalContent.ts'), 'utf8')

  it('does not name a document in prose without giving a way to reach it', () => {
    // "see the subprocessors page" is a dead end: the reader can only guess the
    // URL. Cross-references are rendered as links instead.
    const proseRefs = content.match(/on the [a-z-]+ page\b/g) ?? []
    expect(proseRefs, `prose-only document references: ${proseRefs.join(', ')}`).toEqual([])
  })

  it('points every cross-reference at a document that exists', () => {
    const declared = new Set(
      [...content.matchAll(/^\s*'(\/legal\/[a-z-]+)':/gm)].map(m => m[1]),
    )
    const linked = new Set([...content.matchAll(/to:\s*'(\/legal\/[a-z-]+)'/g)].map(m => m[1]))
    const dangling = [...linked].filter(to => !declared.has(to))
    expect(dangling, `cross-references to undeclared documents: ${dangling.join(', ')}`).toEqual([])
    expect(linked.size).toBeGreaterThan(0)
  })
})
