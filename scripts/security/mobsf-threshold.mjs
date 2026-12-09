#!/usr/bin/env node
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

export function summarizeMobSFReport(report) {
  const errors = Array.isArray(report?.errors) ? report.errors : []
  const findings = Object.entries(report?.results ?? {}).map(([rule, finding]) => ({
    rule,
    severity: String(finding?.metadata?.severity ?? 'INFO').toUpperCase(),
    files: (finding?.files ?? []).map((file) => file.file_path).filter(Boolean),
  }))
  return {
    errors,
    blocking: findings.filter((finding) => ['ERROR', 'CRITICAL'].includes(finding.severity)),
    warnings: findings.filter((finding) => finding.severity === 'WARNING'),
    informational: findings.filter((finding) => finding.severity === 'INFO'),
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const reportPath = process.argv[2]
  if (!reportPath) {
    console.error('Usage: node scripts/security/mobsf-threshold.mjs <mobsfscan.json>')
    process.exit(2)
  }

  let report
  try {
    report = JSON.parse(readFileSync(reportPath, 'utf8'))
  } catch (error) {
    console.error(`Unable to read MobSFscan report: ${error instanceof Error ? error.message : String(error)}`)
    process.exit(2)
  }

  const summary = summarizeMobSFReport(report)
  console.log(`MobSFscan severity summary: ${summary.blocking.length} blocking, ${summary.warnings.length} warnings, ${summary.informational.length} informational`)

  for (const finding of summary.blocking) {
    console.error(`BLOCKING ${finding.severity}: ${finding.rule}${finding.files.length ? ` — ${finding.files.join(', ')}` : ''}`)
  }
  for (const finding of summary.warnings) {
    console.warn(`REVIEW ${finding.rule}${finding.files.length ? ` — ${finding.files.join(', ')}` : ''}`)
  }

  if (summary.errors.length || summary.blocking.length) {
    for (const error of summary.errors) console.error(`MobSFscan error: ${String(error)}`)
    process.exit(1)
  }
}
