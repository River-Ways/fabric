#!/usr/bin/env node
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

export function summarizeTruffleHogJsonl(input) {
  const findings = []
  for (const line of String(input ?? '').split(/\r?\n/).filter(Boolean)) {
    const item = JSON.parse(line)
    const git = item?.SourceMetadata?.Data?.Git ?? {}
    findings.push({
      detector: item?.DetectorName ?? 'Unknown',
      verified: item?.Verified === true,
      source: item?.SourceName ?? 'Unknown',
      file: git?.file ?? null,
      commit: git?.commit ?? null,
      line: git?.line ?? null,
    })
  }
  return {
    findings,
    verifiedCount: findings.filter((finding) => finding.verified).length,
    unverifiedCount: findings.filter((finding) => !finding.verified).length,
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const inputPath = process.argv[2]
  const outputPath = process.argv[3]
  if (!inputPath || !outputPath) {
    console.error('Usage: node scripts/security/trufflehog-summary.mjs <raw-jsonl> <redacted-summary.json>')
    process.exit(2)
  }
  try {
    const summary = summarizeTruffleHogJsonl(readFileSync(inputPath, 'utf8'))
    writeFileSync(outputPath, JSON.stringify(summary, null, 2) + '\n')
    console.log(`TruffleHog: ${summary.verifiedCount} verified, ${summary.unverifiedCount} unverified candidates`)
    for (const finding of summary.findings) {
      console.log(`${finding.verified ? 'VERIFIED' : 'REVIEW'} ${finding.detector}: ${finding.file ?? 'unknown file'}${finding.line ? `:${finding.line}` : ''} [${finding.commit ?? 'unknown commit'}]`)
    }
  } catch (error) {
    console.error(`Unable to summarize TruffleHog output: ${error instanceof Error ? error.message : String(error)}`)
    process.exit(2)
  }
}
