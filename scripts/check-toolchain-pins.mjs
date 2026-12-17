#!/usr/bin/env node
/**
 * Guard against floating CI toolchains.
 *
 * deno.lock and package-lock.json pin CONTENT. A workflow that asks for
 * "v2.x" or "latest" resolves a different toolchain over time, so the same
 * commit can pass on one day and fail on the next with no code change. That is
 * exactly how the edge-function gate broke: it passed on fddd95f and failed on
 * 82a479e, a docs-only commit, because setup-deno resolved a newer 2.x whose
 * remote resolution no longer matched the committed lock.
 *
 * Fails on a floating deno/node version. Exact versions are allowed.
 */
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const DIR = '.github/workflows'
const FLOATING = /^(latest|\d+\.x|\d+\.\d+\.x|v\d+\.x|v\d+\.\d+\.x|\*)$/i
const failures = []

for (const file of readdirSync(DIR).filter((f) => f.endsWith('.yml') || f.endsWith('.yaml'))) {
  const text = readFileSync(join(DIR, file), 'utf8')
  const lines = text.split('\n')
  lines.forEach((line, i) => {
    const m = line.match(/^\s*(deno-version|node-version)\s*:\s*['"]?([^'"\s#]+)['"]?/)
    if (!m) return
    const [, key, value] = m
    if (FLOATING.test(value)) {
      failures.push(`${file}:${i + 1}  ${key}: ${value}  (floating — pin an exact version)`)
    }
  })
}

if (failures.length) {
  console.error('FLOATING TOOLCHAIN VERSIONS:')
  for (const f of failures) console.error('  ✗ ' + f)
  console.error('\nPin the exact version that produced the committed lockfile.')
  process.exit(1)
}
console.log('OK: no floating deno/node toolchain versions in .github/workflows')
