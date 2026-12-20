/**
 * CLI for the catalogue claim check.
 *
 * Usage: npx tsx scripts/validate-feature-catalogue.ts [--json]
 */
import { validateFeatureCatalogue } from './lib/featureCatalogueClaims'

const report = validateFeatureCatalogue(process.cwd())

if (process.argv.includes('--json')) {
  console.log(JSON.stringify(report, null, 2))
} else {
  console.log('| Feature | Route | Route registered | Tool | Module | Module ready | Verdict |')
  console.log('| --- | --- | --- | --- | --- | --- | --- |')
  for (const row of report.rows) {
    const ready = row.moduleReady === null ? '—' : row.moduleReady ? 'yes' : 'no'
    console.log(
      `| ${row.name} | ${row.route || '—'} | ${row.routeOk ? 'yes' : 'NO'} | ${row.toolKey || '—'}${row.toolOk ? '' : ' (unknown)'} | ${row.moduleKey || '—'} | ${ready} | ${row.verdict} |`,
    )
  }
  console.log('')
  console.log(`available entries: ${report.rows.length}`)
  console.log(`claim failures: ${report.failures.length}`)
  console.log(`gated off (module ready=false): ${report.gated.length}`)
  console.log(`module without a plan tier: ${report.untiered.length}`)
}

process.exit(report.failures.length > 0 ? 1 : 0)
