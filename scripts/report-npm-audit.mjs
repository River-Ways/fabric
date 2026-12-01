#!/usr/bin/env node
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const SEVERITIES = ['critical', 'high', 'moderate', 'low', 'info']
const SEVERITY_RANK = { critical: 5, high: 4, moderate: 3, low: 2, info: 1, unknown: 0 }

export function parseAuditReport(input) {
  let document
  try {
    document = JSON.parse(input)
  } catch (error) {
    throw new Error(`npm audit report is not valid JSON: ${error.message}`)
  }

  const rawCounts = document?.metadata?.vulnerabilities
  if (!rawCounts || typeof rawCounts !== 'object' || Array.isArray(rawCounts)) {
    throw new Error('npm audit report is missing metadata.vulnerabilities; refusing to treat an incomplete report as clean')
  }

  const counts = Object.fromEntries(SEVERITIES.map(severity => {
    const value = rawCounts[severity] ?? 0
    if (!Number.isInteger(value) || value < 0) {
      throw new Error(`npm audit report has an invalid ${severity} vulnerability count`)
    }
    return [severity, value]
  }))
  counts.total = Number.isInteger(rawCounts.total) && rawCounts.total >= 0
    ? rawCounts.total
    : SEVERITIES.reduce((sum, severity) => sum + counts[severity], 0)

  const rawVulnerabilities = document.vulnerabilities ?? {}
  if (typeof rawVulnerabilities !== 'object' || Array.isArray(rawVulnerabilities)) {
    throw new Error('npm audit report has an invalid vulnerabilities map')
  }

  const vulnerabilities = Object.entries(rawVulnerabilities).map(([name, value]) => {
    if (!value || typeof value !== 'object') {
      throw new Error(`npm audit report has an invalid entry for ${name}`)
    }
    const via = Array.isArray(value.via)
      ? value.via.map(item => typeof item === 'string' ? item : item?.title).filter(Boolean)
      : []
    return {
      name,
      severity: SEVERITIES.includes(value.severity) ? value.severity : 'unknown',
      direct: value.isDirect === true,
      range: typeof value.range === 'string' ? value.range : '',
      fixAvailable: value.fixAvailable === true
        ? 'yes'
        : value.fixAvailable === false
          ? 'no'
          : value.fixAvailable && typeof value.fixAvailable === 'object'
            ? 'yes (version change)'
            : 'unknown',
      via,
    }
  }).sort((a, b) =>
    (SEVERITY_RANK[b.severity] - SEVERITY_RANK[a.severity]) || a.name.localeCompare(b.name),
  )

  return { counts, vulnerabilities }
}

export function hasHighOrCritical(report) {
  return report.counts.high > 0 || report.counts.critical > 0
}

export function formatAuditReport(report) {
  const { counts, vulnerabilities } = report
  const summary = SEVERITIES.map(severity => `${severity}=${counts[severity]}`).join(' ')
  const lines = [`npm audit: total=${counts.total} ${summary}`]
  for (const item of vulnerabilities) {
    const reasons = item.via.length ? `; via ${item.via.join(', ')}` : ''
    lines.push(
      `${item.severity.toUpperCase()} ${item.name} (${item.direct ? 'direct' : 'transitive'}; range=${item.range || 'unspecified'}; fix=${item.fixAvailable})${reasons}`,
    )
  }
  if (vulnerabilities.length === 0) lines.push('No vulnerable packages were listed by npm audit.')
  return lines.join('\n')
}

function main() {
  const reportPath = process.argv[2]
  if (!reportPath) {
    console.error('Usage: node scripts/report-npm-audit.mjs <npm-audit.json> [--fail-high]')
    process.exitCode = 2
    return
  }

  try {
    const report = parseAuditReport(readFileSync(resolve(reportPath), 'utf8'))
    console.log(formatAuditReport(report))
    if (process.argv.includes('--fail-high') && hasHighOrCritical(report)) {
      console.error(`FAIL: ${report.counts.high + report.counts.critical} high/critical npm audit findings require remediation or an explicitly reviewed exception.`)
      process.exitCode = 1
      return
    }
    console.log('PASS: npm audit severity policy satisfied.')
  } catch (error) {
    console.error(`FAIL: ${error.message}`)
    process.exitCode = 1
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main()
}
