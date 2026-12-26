import fs from 'node:fs'
import path from 'node:path'

/**
 * Preflight for a deploy: resolve the same mode-specific public Vite config
 * that Vite will compile, then verify that it targets the intended project.
 * Publishable keys are deliberately public; service-role/provider secrets are
 * never read by this client-side build check.
 */
const REQUIRE = process.env.REQUIRE_DEPLOY_ENV === '1'
const mode = process.env.AVENIZE_BUILD_MODE || 'development'
const expectedProjects = {
  production: 'kgsgqvatyleetyquffya',
  preview: 'dirvyyngmsmphtgvkjoh',
  development: 'dirvyyngmsmphtgvkjoh',
}

const problems = []
if (!Object.hasOwn(expectedProjects, mode)) {
  problems.push(`AVENIZE_BUILD_MODE '${mode}' is unsupported (use production, preview or development)`)
}

function readEnvFile(file) {
  if (!fs.existsSync(file)) return {}
  const values = {}
  for (const rawLine of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim()
    if (!line || line.startsWith('#')) continue
    const match = line.match(/^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/)
    if (!match) continue
    let value = match[2].trim()
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) value = value.slice(1, -1)
    else value = value.replace(/\s+#.*$/, '')
    values[match[1]] = value
  }
  return values
}

// Match Vite's relevant precedence: .env, .env.local, .env.[mode],
// .env.[mode].local. Explicit process environment values take final priority.
const fileValues = Object.assign(
  {},
  readEnvFile(path.resolve('.env')),
  readEnvFile(path.resolve('.env.local')),
  readEnvFile(path.resolve(`.env.${mode}`)),
  readEnvFile(path.resolve(`.env.${mode}.local`)),
)
const valueFor = name => (process.env[name] ?? fileValues[name] ?? '').trim()

const PLACEHOLDER_SUPABASE_HOST = 'placeholder.supabase.co'

const REQUIRED = {
  VITE_SUPABASE_URL: {
    test: value => /^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(value),
    why: 'the client cannot reach the database without it',
  },
  VITE_SUPABASE_ANON_KEY: {
    test: value => /^sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}$/.test(value) || /^eyJ[A-Za-z0-9_-]{20,}\./.test(value),
    why: 'no request can be authorized without a publishable client key',
  },
}

for (const [name, rule] of Object.entries(REQUIRED)) {
  const value = valueFor(name)
  if (!value) {
    problems.push(`${name} is not set in .env.${mode} or the build environment — ${rule.why}`)
    continue
  }
  if (value.toLowerCase().includes(PLACEHOLDER_SUPABASE_HOST)) {
    problems.push(`${name} still targets the placeholder Supabase host — ${rule.why}`)
    continue
  }
  if (/^YOUR_|REPLACE_|_HERE$|^changeme$/i.test(value)) {
    problems.push(`${name} is still a placeholder value — ${rule.why}`)
    continue
  }
  if (!rule.test(value)) {
    problems.push(`${name} is malformed — ${rule.why}`)
  }
}

const url = valueFor('VITE_SUPABASE_URL')
if (url && expectedProjects[mode]) {
  try {
    const parsed = new URL(url)
    const expectedHost = `${expectedProjects[mode]}.supabase.co`
    if (parsed.protocol !== 'https:' || parsed.hostname !== expectedHost || parsed.pathname !== '/') {
      problems.push(`VITE_SUPABASE_URL targets '${parsed.host}', but ${mode} must target '${expectedHost}'`)
    }
  } catch {
    problems.push('VITE_SUPABASE_URL is not a valid absolute URL')
  }
}

if (problems.length === 0) {
  console.log(`Deploy environment preflight passed (${mode}: ${expectedProjects[mode]}).`)
  process.exit(0)
}

const level = REQUIRE ? 'FAIL' : 'WARN'
for (const problem of problems) console.error(`${level}: ${problem}`)
if (REQUIRE) {
  console.error(`\nThe ${mode} build is incomplete. Populate .env.${mode} with the correct public Supabase URL and publishable key.`)
  process.exit(1)
}
console.error('\nWARN: continuing because REQUIRE_DEPLOY_ENV is not set (local build-only context).')
