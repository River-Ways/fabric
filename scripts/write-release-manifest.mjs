#!/usr/bin/env node
/**
 * Write a public, non-secret release identity into the static artifact.
 * CI supplies VITE_GIT_SHA; local builds are explicitly marked as local.
 */
import { writeFile } from 'node:fs/promises'

const commit = (process.env.VITE_GIT_SHA ?? '').trim() || 'local'
if (commit !== 'local' && !/^[0-9a-f]{7,64}$/i.test(commit)) {
  console.error('FAIL: VITE_GIT_SHA must be a full or abbreviated Git commit SHA.')
  process.exit(1)
}

const payload = {
  application: 'avenize',
  commit,
  builtAt: new Date().toISOString(),
}

await writeFile('dist/release.json', `${JSON.stringify(payload, null, 2)}\n`, 'utf8')
console.log(`Release manifest written for ${commit}.`)
