import { readFile, writeFile, stat } from 'node:fs/promises'
import { walkFiles } from './lib/walk-files.mjs'

const OLD = 'https://avenize.riverwayse.com'
const NEW = 'https://avenize.com'
const root = new URL('../dist/', import.meta.url)

await stat(new URL('.', root))
const files = await walkFiles(root.pathname, (file) => /\.(html?|json|xml|txt|js|css|mjs|map)$/i.test(file), { followSymlinks: false })

for (const file of files) {
  const before = await readFile(file, 'utf8')
  const after = before.replaceAll(OLD, NEW)
  if (after !== before) await writeFile(file, after)
}

console.log(`Production domain normalization complete: ${OLD} -> ${NEW}`)
