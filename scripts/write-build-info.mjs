import { mkdir, writeFile } from 'node:fs/promises'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { getBuildId } from './lib/build-id.mjs'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const output = resolve(root, 'dist/build-info.json')
const buildId = getBuildId({ required: true })

await mkdir(dirname(output), { recursive: true })
await writeFile(output, JSON.stringify({ buildId }) + '\n', 'utf8')
console.log(`Wrote no-cache build identity: ${buildId}`)
