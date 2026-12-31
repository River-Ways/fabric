#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { resolve } from 'node:path'

/**
 * Preview-only Vercel deployment policy.
 *
 * Vercel ignoreCommand contract: exit 0 = skip; exit 1 = continue.
 * Documentation, tests and workflow-only commits do not need a new Preview
 * artifact. This compares the current commit with its immediate predecessor;
 * any code-bearing commit triggers a fresh Preview build.
 */
const NON_RUNTIME_PATHS = [/^docs\//, /^tests\//, /^\.github\//, /^[^/]+\.md$/]

export function shouldBuildPreview(branch, changedFiles) {
  if (!branch || branch === 'main') return false
  // If Git history/environment is unavailable, fail open and build Preview.
  if (!Array.isArray(changedFiles)) return true
  if (changedFiles.length === 0) return false
  return changedFiles.some((file) => !NON_RUNTIME_PATHS.some((pattern) => pattern.test(file)))
}

function getChangedFiles() {
  const previous = process.env.VERCEL_GIT_PREVIOUS_SHA
  const current = process.env.VERCEL_GIT_COMMIT_SHA
  if (!previous || !current) return null
  try {
    const output = execFileSync('git', ['diff', '--name-only', previous, current], { encoding: 'utf8' })
    return output.split('\n').map((file) => file.trim()).filter(Boolean)
  } catch {
    // Missing shallow-clone history must not suppress a potentially required build.
    return null
  }
}

function run() {
  const branch = (process.env.VERCEL_GIT_COMMIT_REF ?? '').trim()
  const target = (process.env.VERCEL_ENV ?? '').trim()
  const pullRequestId = (process.env.VERCEL_GIT_PULL_REQUEST_ID ?? '').trim()
  const changedFiles = getChangedFiles()

  if (!branch || branch === 'main' || target !== 'preview' || !pullRequestId) {
    console.log('Skipping Vercel deployment: main remains disabled and Git branch context is required.')
    process.exit(0)
  }

  if (!shouldBuildPreview(branch, changedFiles)) {
    console.log('Skipping Vercel Preview: this commit changes only documentation, tests or GitHub workflows.')
    process.exit(0)
  }

  console.log(`Allowing isolated Vercel Preview deployment for PR #${pullRequestId} on branch: ${branch}`)
  process.exit(1)
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  run()
}
