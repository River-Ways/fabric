import { copyFile, mkdir, access } from 'node:fs/promises'
import { dirname, join } from 'node:path'
const root=process.cwd()
const files=[['@fontsource-variable/plus-jakarta-sans/files/plus-jakarta-sans-latin-wght-normal.woff2','public/fonts/plus-jakarta-sans-latin-wght-normal.woff2'],['@fontsource-variable/fraunces/files/fraunces-latin-wght-normal.woff2','public/fonts/fraunces-latin-wght-normal.woff2'],['@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-wght-normal.woff2','public/fonts/jetbrains-mono-latin-wght-normal.woff2'],['@fontsource-variable/plus-jakarta-sans/LICENSE','public/fonts/PLUS-JAKARTA-SANS-OFL.txt'],['@fontsource-variable/fraunces/LICENSE','public/fonts/FRAUNCES-OFL.txt'],['@fontsource-variable/jetbrains-mono/LICENSE','public/fonts/JETBRAINS-MONO-OFL.txt']]
await mkdir(join(root,'public/fonts'),{recursive:true})
for(const [source,destination] of files){const from=join(root,'node_modules',source);await access(from);await mkdir(dirname(join(root,destination)),{recursive:true});await copyFile(from,join(root,destination))}
console.log('Copied approved self-hosted font files and SIL Open Font Licenses.')
