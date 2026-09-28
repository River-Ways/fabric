#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const ROOT = path.resolve('src')
const UI_DIRS = [path.join(ROOT, 'pages'), path.join(ROOT, 'components')]
const EXTENSIONS = new Set(['.ts', '.tsx'])
const findings = []

function walk(dir) {
  if (!fs.existsSync(dir)) return
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const file = path.join(dir, entry.name)
    if (entry.isDirectory()) walk(file)
    else if (EXTENSIONS.has(path.extname(entry.name))) {
      const source = fs.readFileSync(file, 'utf8')
      const patterns = [
        /\.toLocaleDateString\s*\(/g,
        /\.toLocaleTimeString\s*\(/g,
        /\.toLocaleString\s*\(/g,
        /new\s+Intl\.(?:DateTimeFormat|NumberFormat)\s*\(/g,
      ]
      for (const pattern of patterns) {
        for (const match of source.matchAll(pattern)) {
          const line = source.slice(0, match.index).split('\n').length
          findings.push(path.relative(process.cwd(), file) + ':' + line + ' ' + match[0].trim())
        }
      }
    }
  }
}

for (const dir of UI_DIRS) walk(dir)

if (findings.length) {
  console.error('Localization format gate failed. UI code must use src/lib/format.ts for presentation formatting.')
  for (const finding of findings) console.error(' - ' + finding)
  process.exit(1)
}
console.log('Localization format gate passed: no UI formatting bypasses detected.')
