import fs from 'node:fs'
import path from 'node:path'

const roots = ['src', 'supabase/functions', 'cloudflare', 'scripts', '.github']
const files = []
function walk(dir) {
  if (!fs.existsSync(dir)) return
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (['node_modules','.git','dist','coverage'].includes(entry.name)) continue
    const full = path.join(dir, entry.name)
    if (entry.isDirectory()) walk(full)
    else if (/\.(ts|tsx|js|mjs|cjs|json|yml|yaml|toml|env)$/.test(entry.name)) files.push(full)
  }
}
for (const root of roots) walk(root)

const failures = []
const privateClientNames = [
  'SUPABASE_SERVICE_ROLE_KEY','SUPABASE_SECRET_KEY','PAYSTACK_SECRET_KEY',
  'PAYSTACK_WEBHOOK_SECRET','RESEND_API_KEY','RESEND_WEBHOOK_SECRET',
  'OPENAI_API_KEY','ANTHROPIC_API_KEY','PADDLE_API_KEY'
]
for (const file of files) {
  const source = fs.readFileSync(file, 'utf8')
  if (file.startsWith('src' + path.sep)) {
    for (const name of privateClientNames) {
      if (new RegExp('(?:import\\.meta\\.env\\.' + name + '|process\\.env\\.' + name + '|\\b' + name + '\\s*=)').test(source)) {
        failures.push(file + ': private secret reference ' + name + ' in client source')
      }
    }
    if (/document\.cookie\s*=|document\.cookie\s*\+?=/.test(source)) failures.push(file + ': browser cookie write')
  }
  if (/-----BEGIN (?:RSA|EC|OPENSSH|PRIVATE) KEY-----/.test(source)) failures.push(file + ': private key material')
  if (/(?:sk_(?:live|test)_[A-Za-z0-9]{16,}|whsec_[A-Za-z0-9]{16,})/.test(source)) failures.push(file + ': provider secret-shaped token')
}
if (failures.length) {
  console.error(failures.join('\n'))
  process.exit(1)
}
console.log('ASAL-5 secret scan PASS (' + files.length + ' files inspected)')
