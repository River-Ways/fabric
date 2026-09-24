/**
 * Guard for the route-state audit's false-green class (§21).
 *
 * The audit detects rendered states textually. A bare
 * `import ErrorState from '...'` satisfied the naive substring test while
 * rendering nothing, so four pages were scored as having an ERROR state they
 * never displayed. A gate that awards coverage for an unused import cannot be
 * trusted to certify the constitution.
 *
 * These tests call the real detector rather than asserting against the script
 * source, so they fail if the marker logic regresses.
 */
import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { join } from 'node:path'

const ROOT = join(__dirname, '../../..')

/** Run the detector over a source string via the audit's own Python module. */
function coverageOf(source: string): Record<string, boolean> {
  const script = [
    'import json, sys',
    `sys.path.insert(0, ${JSON.stringify(join(ROOT, 'scripts'))})`,
    'import route_ui_audit as R',
    'print(json.dumps(R.state_coverage(sys.stdin.read())))',
  ].join('\n')
  const out = execFileSync('python3', ['-c', script], { input: source, encoding: 'utf8' })
  return JSON.parse(out) as Record<string, boolean>
}

function page(name: string): string {
  return readFileSync(join(ROOT, 'src/pages', `${name}.tsx`), 'utf8')
}

describe('route-state audit — coverage must mean rendered, not imported', () => {
  it('does NOT award ERROR coverage for an import that is never rendered', () => {
    const cov = coverageOf(`
import ErrorState from '../components/ErrorState'
import { supabase } from '../lib/supabase'
export default function P() {
  const [d, setD] = useState([])
  useEffect(() => { supabase.from('t').select('*').then(({ data }) => setD(data || [])) }, [])
  return <div>{d.length} rows</div>
}
`)
    expect(cov.ERROR).toBe(false)
  })

  it('DOES award ERROR coverage when the branch is actually rendered', () => {
    const cov = coverageOf(`
import ErrorState from '../components/ErrorState'
import { supabase } from '../lib/supabase'
export default function P() {
  const [err, setErr] = useState(null)
  useEffect(() => { supabase.from('t').select('*').then(({ error }) => setErr(error ? 'x' : null)) }, [])
  if (err) return <ErrorState title="unavailable" description={err} onRetry={() => {}} />
  return <div>ok</div>
}
`)
    expect(cov.ERROR).toBe(true)
  })

  const RENDERING = [
    'LabQC', 'Equipment', 'Organogram', 'Requisitions', 'Subsidiaries',
    'CompanyWall', 'Events', 'OrganizationalMemory',
  ]

  it.each(RENDERING)('%s really renders its error branch', (name: string) => {
    expect(coverageOf(page(name)).ERROR).toBe(true)
  })
})
