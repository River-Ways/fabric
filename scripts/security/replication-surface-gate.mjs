#!/usr/bin/env node
/**
 * Pre-Ads public-surface gate.
 *
 * This is a defensive release check, not a promise that frontend code can be
 * hidden. Anything shipped to a browser is observable and must be treated as
 * public. Proprietary server-side logic and credentials must remain server-side.
 */
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const mode = process.argv.includes('--artifacts-only')
  ? 'artifacts'
  : process.argv.includes('--source-only')
    ? 'source'
    : 'all'
const failures = []
const notes = []
const MAX_FILE_BYTES = 10 * 1024 * 1024
const forbiddenNames = /(^|\/)(?:\.env(?:\..*)?|id_rsa|id_ed25519|service-account(?:\.[^/]*)?|credentials(?:\.[^/]*)?)$/i
const forbiddenExtensions = /\.(?:pem|key|p12|pfx|jks|crt|cer|der|map)$/i
const privateKeyMaterial = /-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----/
const providerSecretMaterial = /(?:sk_(?:live|test)_[A-Za-z0-9]{16,}|whsec_[A-Za-z0-9]{16,})/

function walk(directory) {
  if (!fs.existsSync(directory)) return []
  const files = []
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    if (entry.name === '.git' || entry.name === 'node_modules') continue
    const full = path.join(directory, entry.name)
    if (entry.isSymbolicLink()) continue
    if (entry.isDirectory()) files.push(...walk(full))
    else if (entry.isFile()) files.push(full)
  }
  return files
}

function hasExposedSourceMapReference(content, sourceFile) {
  const references = content.matchAll(/sourceMappingURL\\s*=\\s*([^\\s*]+)/g)
  for (const match of references) {
    const raw = match[1].replace(/\\*\\/$/, '').replace(/^['"]|['"]$/g, '')
    if (/^data:application\\/json/i.test(raw) || /^(?:https?:)?\\/\\//i.test(raw)) return true
    const reference = raw.split(/[?#]/, 1)[0]
    try {
      const decoded = decodeURIComponent(reference)
      const target = decoded.startsWith('/')
        ? path.join(root, 'dist', decoded.slice(1))
        : path.resolve(path.dirname(sourceFile), decoded)
      if (fs.existsSync(target) && fs.statSync(target).isFile()) return true
    } catch {
      return true
    }
  }
  return false
}

function inspectPublicFiles(directory, label) {
  for (const file of walk(directory)) {
    const relative = path.relative(root, file).split(path.sep).join('/')
    if (forbiddenNames.test(relative) || forbiddenExtensions.test(file)) {
      failures.push(label + ': prohibited public artifact path ' + relative)
      continue
    }
    const stat = fs.statSync(file)
    if (stat.size > MAX_FILE_BYTES) {
      notes.push(label + ': skipped oversized file ' + relative)
      continue
    }
    const content = fs.readFileSync(file)
    const sample = content.toString('utf8')
    if (privateKeyMaterial.test(sample)) failures.push(label + ': private-key material in ' + relative)
    if (providerSecretMaterial.test(sample)) failures.push(label + ': provider-secret-shaped token in ' + relative)
    if (label === 'build' && hasExposedSourceMapReference(sample, file)) {
      failures.push('build: source map reference in ' + relative)
    }
  }
}

function sourceChecks() {
  const viteConfigPath = ['vite.config.ts', 'vite.config.js'].find((file) => fs.existsSync(path.join(root, file)))
  if (!viteConfigPath) {
    failures.push('source: Vite build configuration is missing')
  } else {
    const config = fs.readFileSync(path.join(root, viteConfigPath), 'utf8')
    if (!/sourcemap\s*:\s*false/.test(config)) {
      failures.push('source: Vite must explicitly disable production source maps')
    }
  }

  const ignorePath = path.join(root, '.gitignore')
  if (!fs.existsSync(ignorePath)) {
    failures.push('source: .gitignore is missing')
  } else {
    const ignore = fs.readFileSync(ignorePath, 'utf8')
    for (const pattern of ['.env', '.env.*', '!.env.example', '!.env.*.example', '*.pem', '*.key', '*.p12', '*.pfx', '*.jks', '*.crt', '*.cer', '*.der']) {
      if (!ignore.split(/\r?\n/).some((line) => line.trim() === pattern)) {
        failures.push('source: .gitignore must contain ' + pattern)
      }
    }
  }

  const publicDirectory = path.join(root, 'public')
  if (fs.existsSync(publicDirectory)) inspectPublicFiles(publicDirectory, 'public')
  else notes.push('source: no public/ directory; static public-file scan skipped')
}

function artifactChecks() {
  const dist = path.join(root, 'dist')
  if (!fs.existsSync(dist) || !fs.statSync(dist).isDirectory()) {
    failures.push('build: dist/ is missing; run after the production build')
    return
  }
  inspectPublicFiles(dist, 'build')
  const htmlFiles = walk(dist).filter((file) => file.endsWith('.html'))
  for (const file of htmlFiles) {
    const html = fs.readFileSync(file, 'utf8')
    if (hasExposedSourceMapReference(html, file)) {
      failures.push('build: source map reference in ' + path.relative(root, file))
    }
  }
  if (!htmlFiles.length) failures.push('build: no HTML entrypoint found in dist/')
}

if (mode !== 'artifacts') sourceChecks()
if (mode !== 'source') artifactChecks()

if (failures.length) {
  console.error('SECURITY: public-surface / replication-defence gate FAILED')
  for (const failure of failures) console.error('- ' + failure)
  process.exit(1)
}
console.log('SECURITY: public-surface / replication-defence gate PASS (' + mode + ')')
for (const note of notes) console.warn('NOTE ' + note)
console.log('Boundary: browser-delivered code and assets are public; keep secrets, privileged logic, tenant data and proprietary server-side rules behind authenticated server boundaries.')
