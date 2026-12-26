import { copyFile, mkdir } from 'node:fs/promises'
import { resolve, join } from 'node:path'

const root = process.cwd()
const target = process.argv[2] === 'dist' ? 'dist' : 'public'
const fontDirectory = join(root, target, 'fonts')
const fonts = [
  ['@fontsource-variable/fraunces/files/fraunces-latin-wght-normal.woff2', 'avenize-fraunces-latin.woff2'],
  ['@fontsource-variable/fraunces/files/fraunces-latin-ext-wght-normal.woff2', 'avenize-fraunces-latin-ext.woff2'],
  ['@fontsource-variable/plus-jakarta-sans/files/plus-jakarta-sans-latin-wght-normal.woff2', 'avenize-plus-jakarta-sans-latin.woff2'],
  ['@fontsource-variable/plus-jakarta-sans/files/plus-jakarta-sans-latin-ext-wght-normal.woff2', 'avenize-plus-jakarta-sans-latin-ext.woff2'],
  ['@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-wght-normal.woff2', 'avenize-jetbrains-mono-latin.woff2'],
  ['@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-ext-wght-normal.woff2', 'avenize-jetbrains-mono-latin-ext.woff2'],
]
await mkdir(fontDirectory, { recursive: true })
for (const [source, destination] of fonts) {
  await copyFile(resolve(root, 'node_modules', source), join(fontDirectory, destination))
}
