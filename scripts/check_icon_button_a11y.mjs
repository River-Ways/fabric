#!/usr/bin/env node
/**
 * Guard: every icon-only button must have an accessible name.
 *
 * A <button> whose only content is an icon has no accessible name, so screen
 * readers announce it as just "button". WCAG 2.2 AA (4.1.2 Name, Role, Value)
 * requires a name. This check fails when an icon-only button lacks
 * aria-label / aria-labelledby / title.
 *
 * The test is deliberately narrow: it only flags a button whose inner content,
 * after trimming, is exactly one self-closing element. Buttons with a text
 * label, a ternary that yields text, or an aria-label are not reported.
 */
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) walk(full, out)
    else if (full.endsWith('.tsx')) out.push(full)
  }
  return out
}

/** Index of the '>' closing a JSX opening tag, brace/quote aware. */
function openTagEnd(text, start) {
  let i = start
  let depth = 0
  let quote = null
  while (i < text.length) {
    const ch = text[i]
    if (quote) {
      if (ch === quote) quote = null
    } else if (ch === '"' || ch === "'") {
      quote = ch
    } else if (ch === '{') {
      depth += 1
    } else if (ch === '}') {
      depth -= 1
    } else if (ch === '>' && depth === 0) {
      return i
    }
    i += 1
  }
  return -1
}

const failures = []
const btnRe = /<button\b/g

for (const file of walk(join(root, 'src'))) {
  const text = readFileSync(file, 'utf8')
  const rel = file.slice(root.length + 1)
  let m
  while ((m = btnRe.exec(text))) {
    const end = openTagEnd(text, m.index)
    if (end < 0) continue
    const opening = text.slice(m.index, end)
    if (/\baria-label|\baria-labelledby|\btitle=/.test(opening)) continue
    const innerEnd = text.indexOf('</button>', end + 1)
    if (innerEnd < 0) continue
    const inner = text.slice(end + 1, innerEnd).trim()
    if (/^<[A-Za-z][\w.]*\b[^>]*\/>$/.test(inner)) {
      const line = text.slice(0, m.index).split('\n').length
      failures.push(`${rel}:${line}: <button> is icon-only with no accessible name (${inner})`)
    }
  }
}

if (failures.length) {
  console.error('ICON BUTTON ACCESSIBILITY FAIL:')
  for (const f of failures) console.error(`  - ${f}`)
  process.exit(1)
}
console.log('ICON BUTTON ACCESSIBILITY PASS: every icon-only button has an accessible name')
