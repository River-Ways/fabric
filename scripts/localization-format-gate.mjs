#!/usr/bin/env node
import { existsSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { walkFiles } from './lib/walk-files.mjs'

const ROOT = path.resolve('src')
const UI_DIRS = [path.join(ROOT, 'pages'), path.join(ROOT, 'components')]
const EXTENSIONS = new Set(['.ts', '.tsx'])
const findings = []

for (const dir of UI_DIRS) {
  if (!existsSync(dir)) continue
  for (const file of await walkFiles(dir, (file) => EXTENSIONS.has(path.extname(file)))) {
    const source = readFileSync(file, 'utf8')
    for (const pattern of [
      /\.toLocaleDateString\s*\(/g,
      /\.toLocaleTimeString\s*\(/g,
      /\.toLocaleString\s*\(/g,
      /new\s+Intl\.(?:DateTimeFormat|NumberFormat)\s*\(/g,
    ]) {
      for (const match of source.matchAll(pattern)) {
        const line = source.slice(0, match.index).split('\n').length
        findings.push(path.relative(process.cwd(), file) + ':' + line + ' ' + match[0].trim())
      }
    }
  }
}
if (findings.length) {
  console.error('Localization format gate failed: UI formatting must use src/lib/format.ts.')
  for (const finding of findings) console.error(' - ' + finding)
  process.exit(1)
}
console.log('Localization format gate passed.')
