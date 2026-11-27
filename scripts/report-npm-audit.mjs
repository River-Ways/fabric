#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const reportPath = process.argv[2] || '/tmp/avenize-npm-audit.json'
const report = JSON.parse(readFileSync(reportPath, 'utf8'))
const vulnerabilities = Object.entries(report.vulnerabilities || {}).map(([name, item]) => ({
  name,
  severity: item.severity,
  direct: item.isDirect,
  range: item.range,
  fixAvailable: item.fixAvailable,
  via: (item.via || []).map(advisory => typeof advisory === 'string'
    ? advisory
    : { title: advisory.title, url: advisory.url, range: advisory.range }),
}))
const counts = report.metadata?.vulnerabilities || {}
console.log('NPM_AUDIT_SUMMARY')
console.log(JSON.stringify({
  counts,
  high_or_critical: vulnerabilities.filter(item => ['high', 'critical'].includes(item.severity)),
}, null, 2))
