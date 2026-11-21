import { cpSync, copyFileSync, existsSync, mkdirSync } from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const packageDir = path.join(root, 'node_modules/@fontsource-variable/hanken-grotesk')
const sourceCss = path.join(packageDir, 'wght.css')
const sourceFiles = path.join(packageDir, 'files')
const destination = path.join(root, 'public/fonts/hanken-grotesk')

if (!existsSync(sourceCss) || !existsSync(sourceFiles)) {
  console.error('Hanken Grotesk Fontsource package files are unavailable.')
  process.exit(1)
}

mkdirSync(destination, { recursive: true })
copyFileSync(sourceCss, path.join(destination, 'wght.css'))
cpSync(sourceFiles, path.join(destination, 'files'), { recursive: true })

const license = path.join(packageDir, 'LICENSE')
if (existsSync(license)) copyFileSync(license, path.join(destination, 'LICENSE'))

console.log('Prepared self-hosted Hanken Grotesk assets for public marketing pages.')
