#!/usr/bin/env node
/**
 * Production dependency audit with an explicit severity contract.
 * A complete, valid npm audit JSON report is authoritative; npm CLI exit
 * codes alone are not, because some npm versions return non-zero despite a
 * zero-high/critical report. Network/registry errors and malformed reports
 * remain hard failures.
 */
import { spawnSync } from 'node:child_process'

const result = spawnSync('npm', ['audit', '--omit=dev', '--json'], {
  encoding: 'utf8',
  maxBuffer: 16 * 1024 * 1024,
})

if (result.error) throw result.error

let report
try {
  report = JSON.parse(result.stdout || '')
} catch {
  throw new Error(
    `npm audit did not return a valid JSON report (exit ${result.status}).\n${result.stderr || result.stdout || 'No audit output.'}`,
  )
}

if (report.error) {
  throw new Error(`npm audit registry/report error: ${report.error.summary || report.error.code || 'unknown error'}`)
}

const counts = report.metadata?.vulnerabilities
if (!counts || typeof counts.total !== 'number') {
  throw new Error('npm audit report is missing metadata.vulnerabilities; refusing to treat an incomplete report as clean.')
}

const high = counts.high || 0
const critical = counts.critical || 0
console.log(
  `Production dependency audit: ${counts.total} total; ${critical} critical; ${high} high; ${counts.moderate || 0} moderate; ${counts.low || 0} low.`,
)

if (high > 0 || critical > 0) {
  throw new Error('Production dependencies contain high or critical vulnerabilities.')
}

if (result.status !== 0) {
  const stderr = (result.stderr || '').trim()
  console.warn(
    `npm audit returned exit ${result.status} despite a complete report with no high/critical production vulnerabilities.${stderr ? ` npm stderr: ${stderr}` : ''}`,
  )
}

console.log('Production dependency audit passed: no high or critical vulnerabilities.')
