import { readdir, readFile } from 'node:fs/promises'
import { join, relative } from 'node:path'

const roots = ['src', 'mobile', 'public']
const extensions = new Set(['.ts', '.tsx', '.js', '.jsx', '.css', '.html'])
const ignored = new Set([
  'src/styles/avenize-redesign-closeout.css',
  'src/styles/avenize-public-constitution.css',
])
const legacy = /(?:bg|text|border|ring|from|to|via)-(?:blue|indigo|violet|purple|pink|cyan|sky)-(?:\d{2,3})\b/g
const hardcoded = /#[0-9a-fA-F]{3,8}\b/g
const allowedHex = new Set(['#ffffff', '#fff', '#000000', '#000'])

async function walk(dir) {
  const entries = await readdir(dir, { withFileTypes: true })
  const files = []
  for (const entry of entries) {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) files.push(...await walk(path))
    else if (extensions.has(path.slice(path.lastIndexOf('.')))) files.push(path)
  }
  return files
}

const findings = []
for (const root of roots) {
  try {
    for (const file of await walk(root)) {
      const normalized = file.replaceAll('\\', '/')
      if (ignored.has(normalized)) continue
      const text = await readFile(file, 'utf8')
      const legacyMatches = [...text.matchAll(legacy)]
      for (const match of legacyMatches) {
        const line = text.slice(0, match.index).split('\n').length
        findings.push(`${normalized}:${line} legacy utility ${match[0]}`)
      }
      if (normalized.endsWith('.css') || normalized.endsWith('.html')) {
        for (const match of text.matchAll(hardcoded)) {
          const value = match[0].toLowerCase()
          if (!allowedHex.has(value)) {
            const line = text.slice(0, match.index).split('\n').length
            findings.push(`${normalized}:${line} hard-coded color ${match[0]}`)
          }
        }
      }
    }
  } catch (error) {
    if (error?.code !== 'ENOENT') throw error
  }
}

console.log(`Avenize legacy UI audit: ${findings.length} finding(s)`)
if (findings.length) {
  for (const finding of findings) console.log(`- ${finding}`)
  console.log('\nRuntime quarantine remains intentionally isolated in the canonical Avenize CSS files.')
  process.exitCode = 1
} else {
  console.log('PASS: no legacy utility palette or hard-coded CSS/HTML colors found outside the canonical quarantine files.')
}
