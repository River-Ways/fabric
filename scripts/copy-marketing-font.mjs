#!/usr/bin/env node
import { copyFile, mkdir, readdir } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { dirname, join, resolve } from 'node:path'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const packageFiles = join(root, 'node_modules/@fontsource-variable/hanken-grotesk/files')
const output = join(root, 'dist/fonts/hanken-grotesk-latin-wght-normal.woff2')
const files = await readdir(packageFiles)
const font = files.find((name) => name === 'hanken-grotesk-latin-wght-normal.woff2')

if (!font) {
  throw new Error('Pinned Hanken Grotesk package is missing its Latin variable WOFF2 asset')
}

await mkdir(dirname(output), { recursive: true })
await copyFile(join(packageFiles, font), output)
console.log('Copied self-hosted Hanken Grotesk Variable font for static marketing pages')
