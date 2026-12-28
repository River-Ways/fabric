#!/usr/bin/env node
/**
 * Copy the exact self-hosted Fontsource variable font assets used by the app
 * into the production dist output so static SEO/marketing routes share the same
 * typography without a third-party font request.
 */
import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const packages = ['newsreader', 'plus-jakarta-sans', 'jetbrains-mono']
const destination = path.join(root, 'dist', 'fonts')
await mkdir(destination, { recursive: true })

const output = []
let copied = 0
for (const family of packages) {
  const packageRoot = path.join(root, 'node_modules', '@fontsource-variable', family)
  const stylesheet = path.join(packageRoot, 'wght.css')
  let css = await readFile(stylesheet, 'utf8')
  const urls = [...css.matchAll(/url\((['"]?)([^'")]+)\1\)/g)]
  if (!urls.length) throw new Error(`No font files referenced by ${stylesheet}`)
  for (const match of urls) {
    const source = path.resolve(path.dirname(stylesheet), match[2])
    if (!source.startsWith(packageRoot + path.sep)) throw new Error(`Unexpected font path: ${source}`)
    const filename = `${family}-${path.basename(source)}`
    await copyFile(source, path.join(destination, filename))
    css = css.replaceAll(match[0], `url("/fonts/${filename}")`)
    copied++
  }
  output.push(css)
}
await writeFile(path.join(root, 'dist', 'avenize-fonts.css'), output.join('\n\n'), 'utf8')
console.log(`Copied ${copied} self-hosted font assets for ${packages.join(', ')}.`)
