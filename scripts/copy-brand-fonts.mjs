import { copyFile, mkdir, readFile, access, writeFile } from 'node:fs/promises'
import { join } from 'node:path'

const root = process.cwd()
const fonts = [
  { pkg: '@fontsource-variable/plus-jakarta-sans', css: 'wght.css', family: 'plus-jakarta-sans' },
  { pkg: '@fontsource-variable/fraunces', css: 'wght.css', family: 'fraunces' },
  { pkg: '@fontsource-variable/jetbrains-mono', css: 'wght.css', family: 'jetbrains-mono' },
]

await mkdir(join(root, 'public/fonts'), { recursive: true })
for (const font of fonts) {
  const packageDir = join(root, 'node_modules', font.pkg)
  const css = await readFile(join(packageDir, font.css), 'utf8')
  const matches = [...css.matchAll(/url\((['"]?)(\.\/files\/[^)'"]+\.woff2)\1\)/g)]
  const latin = matches.find(([, , url]) => /-latin-wght-normal\.woff2$/.test(url))
  if (!latin) throw new Error(`No Latin variable WOFF2 found for ${font.pkg}`)
  const source = join(packageDir, latin[2].replace(/^\.\//, ''))
  const destination = join(root, 'public/fonts', `${font.family}-latin-wght-normal.woff2`)
  await access(source)
  await copyFile(source, destination)
  const licenseCandidates = ['LICENSE', 'LICENSE.txt', 'OFL.txt']
  let copiedLicense = false
  for (const name of licenseCandidates) {
    try {
      const license = await readFile(join(packageDir, name), 'utf8')
      await writeFile(join(root, 'public/fonts', `${font.family.toUpperCase()}-OFL.txt`), license)
      copiedLicense = true
      break
    } catch (error) {
      if (error.code !== 'ENOENT') throw error
    }
  }
  if (!copiedLicense) throw new Error(`No bundled license found for ${font.pkg}`)
  console.log(`Copied ${font.family} and its licence.`)
}
