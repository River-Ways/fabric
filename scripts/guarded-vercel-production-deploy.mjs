#!/usr/bin/env node
/**
 * Deliberately guarded manual Vercel Production release.
 *
 * Normal deploy commands target Preview. Production requires:
 * - explicit operator approval,
 * - exact-head Preview evidence,
 * - independent pre-deployment release certification,
 * - verified Vercel/edge security-header parity,
 * - an approved 40-character release SHA,
 * - a clean checkout of that exact SHA on main,
 * - a non-CI local invocation.
 *
 * This script is not called by build, CI, Preview or the default deploy command.
 */
import { spawnSync } from 'node:child_process'

function refuse(reason) {
  console.error(`Vercel Production deploy refused: ${reason}`)
  process.exitCode = 1
}

function git(args) {
  return spawnSync('git', args, { encoding: 'utf8', shell: false })
}

const approvedSha = process.env.AVENIZE_APPROVED_RELEASE_SHA ?? ''
const cliEnv = { ...process.env, VERCEL_TELEMETRY_DISABLED: '1' }

if (process.env.AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1') {
  refuse('AVENIZE_PRODUCTION_RELEASE_APPROVED=1 is required after explicit release approval.')
} else if (process.env.AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS') {
  refuse('AVENIZE_VERCEL_PREVIEW_EVIDENCE=PASS is required for the exact candidate Preview.')
} else if (process.env.AVENIZE_RELEASE_CERTIFICATION !== 'PASS') {
  refuse('AVENIZE_RELEASE_CERTIFICATION=PASS is required after independent pre-deployment release certification.')
} else if (process.env.AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS') {
  refuse('AVENIZE_SECURITY_HEADERS_EVIDENCE=PASS is required after Vercel/edge security-header ownership and live parity are verified.')
} else if (!/^[0-9a-f]{40}$/i.test(approvedSha)) {
  refuse('AVENIZE_APPROVED_RELEASE_SHA must contain the exact approved 40-character Git SHA.')
} else if (process.env.CI) {
  refuse('Production promotion must be an explicit local operator action, not an automatic CI side effect.')
} else {
  const branch = git(['branch', '--show-current'])
  if (branch.status !== 0 || branch.stdout.trim() !== 'main') {
    refuse('the checked-out Git branch must be exactly main.')
  } else {
    const status = git(['status', '--porcelain'])
    if (status.status !== 0 || status.stdout.trim() !== '') {
      refuse('the working tree must be clean before Production promotion.')
    } else {
      const head = git(['rev-parse', 'HEAD'])
      if (head.status !== 0 || head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()) {
        refuse('HEAD does not match AVENIZE_APPROVED_RELEASE_SHA; refusing to deploy a different commit.')
      } else {
        const build = spawnSync('npx', ['--yes', 'vercel@69.11.0', 'build', '--yes', '--prod'], {
          stdio: 'inherit', shell: false, env: cliEnv,
        })
        if (build.error) {
          console.error(`Vercel Production build could not start: ${build.error.message}`)
          process.exitCode = 1
        } else if (build.status !== 0) {
          process.exitCode = build.status ?? 1
        } else {
          const deploy = spawnSync('npx', ['--yes', 'vercel@69.11.0', 'deploy', '--prebuilt', '--prod', '--yes'], {
            stdio: 'inherit', shell: false, env: cliEnv,
          })
          if (deploy.error) {
            console.error(`Vercel Production promotion could not start: ${deploy.error.message}`)
            process.exitCode = 1
          } else {
            process.exitCode = deploy.status ?? 1
          }
        }
      }
    }
  }
}
