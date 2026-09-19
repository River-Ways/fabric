import { access, stat } from 'node:fs/promises'

const required = ['dist/index.html']

for (const artifact of required) {
  try {
    await access(artifact)
    const info = await stat(artifact)
    if (!info.isFile() || info.size === 0) throw new Error('file is missing or empty')
    console.log(`PASS: ${artifact} exists and is non-empty`)
  } catch (error) {
    console.error(`FAIL: ${artifact} is not a valid production build (${error instanceof Error ? error.message : 'unknown error'})`)
    console.error('Run npm run build before attempting the Cloudflare deployment.')
    process.exit(1)
  }
}

console.log('Cloudflare deployment artifact check passed.')
