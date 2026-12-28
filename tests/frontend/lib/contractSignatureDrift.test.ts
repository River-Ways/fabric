import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'

const here = dirname(fileURLToPath(import.meta.url))
const root = resolve(here, '../../..')

/**
 * A function that exists under a DIFFERENT signature than the contract records
 * is worse than a missing one. `CREATE OR REPLACE FUNCTION` cannot replace a
 * function whose identity arguments differ, so replaying the chain ADDS an
 * overload; when the stale overload's parameter names are a subset of the
 * canonical signature, a named-argument call matches both and PostgreSQL
 * refuses it ("Could not choose a best candidate function"). The frontend call
 * then fails permanently, and a presence-only probe reports it healthy.
 *
 * These tests lock the detection contract in the two probe implementations so
 * they cannot disagree about the same object, which is how the live
 * save_meeting_decision arity drift stayed invisible.
 */

const CONTRACT = JSON.parse(
  readFileSync(resolve(root, 'supabase/contract/production_contract.json'), 'utf8'),
) as { functions: Record<string, string[]> }

const VERIFIER = resolve(root, 'scripts/verify_production_contract.py')
const PROBE = resolve(root, 'scripts/probe_rpc_presence.py')

/** Import the verifier's pure classification helper in a Python subprocess. */
function loadVerifier() {
  const script = [
    'import importlib.util, json, sys',
    `sys.path.insert(0, ${JSON.stringify(resolve(root, 'scripts'))})`,
    `spec = importlib.util.spec_from_file_location("vc", ${JSON.stringify(VERIFIER)})`,
    'm = importlib.util.module_from_spec(spec)',
    'spec.loader.exec_module(m)',
    'print(json.dumps({',
    '  "empty": m.signature_body(""),',
    '  "two": m.signature_body("p_meeting_id uuid, p_decision_text text"),',
    '}))',
  ].join('\n')
  const out = execFileSync('python3', ['-c', script], { encoding: 'utf8' })
  return JSON.parse(out) as {
    empty: Record<string, unknown>
    two: Record<string, unknown>
  }
}

describe('contract signature drift detection', () => {
  it('the probe module exposes a DRIFT verdict distinct from MISSING', () => {
    const src = readFileSync(PROBE, 'utf8')
    expect(src).toContain('print("DRIFT")')
    // The verdict must not be folded into MISSING — that is the defect.
    expect(src).toMatch(/live_params is not None[\s\S]{0,80}print\("DRIFT"\)/)
    expect(src).toContain('return 3')
  })

  it('the verifier populates the drift bucket rather than a dead list', () => {
    const src = readFileSync(VERIFIER, 'utf8')
    // The drift list must be appended to somewhere in the classification loop.
    expect(src).toContain('results["drift"].append(entry)')
    expect(src).toContain('SIGNATURE_DRIFT')
    // A signature mismatch must not be counted as OK.
    expect(src).not.toMatch(/live_params[\s\S]{0,120}results\["ok"\]\.append/)
  })

  it('the drift bucket is a failing condition, not a warning', () => {
    const src = readFileSync(VERIFIER, 'utf8')
    expect(src).toContain('failed = len(results["missing"]) + len(results["drift"])')
    const shell = readFileSync(resolve(root, 'scripts/verify-production.sh'), 'utf8')
    expect(shell).toMatch(/DRIFT\)\s+fail/)
  })

  it('the recorded save_meeting_decision signature has four parameters', () => {
    const sig = CONTRACT.functions['save_meeting_decision']
    expect(sig).toBeDefined()
    expect(sig.join(' ')).toContain('p_meeting_id')
    expect(sig.join(' ')).toContain('p_status')
    // The frontend sends exactly three names; the live 3-arg overload is a
    // strict subset, which is what made the call ambiguous.
    const callers = readFileSync(resolve(root, 'src/lib/businessOS.ts'), 'utf8')
    expect(callers).toContain('p_decision_text')
    expect(callers).toContain('p_meeting_id')
    expect(callers).toContain('p_rationale')
  })

  it('signature_body maps a manifest signature to a named-argument payload', () => {
    const { empty, two } = loadVerifier()
    expect(two).toEqual({ p_meeting_id: null, p_decision_text: null })
    expect(empty).toEqual({})
  })

  it('default contract generation never rewrites the historical applied seed migration', () => {
    const tempRoot = mkdtempSync(join(tmpdir(), 'avenize-contract-generator-'))
    try {
      const scriptsDir = join(tempRoot, 'scripts')
      const migrationsDir = join(tempRoot, 'supabase', 'migrations')
      const functionsDir = join(tempRoot, 'supabase', 'functions')
      const contractDir = join(tempRoot, 'supabase', 'contract')
      const sourceDir = join(tempRoot, 'src')
      mkdirSync(scriptsDir, { recursive: true })
      mkdirSync(migrationsDir, { recursive: true })
      mkdirSync(functionsDir, { recursive: true })
      mkdirSync(contractDir, { recursive: true })
      mkdirSync(sourceDir, { recursive: true })

      const generator = join(scriptsDir, 'generate_contract_manifest.py')
      writeFileSync(generator, readFileSync(resolve(root, 'scripts/generate_contract_manifest.py')))
      const historicalMigration = join(migrationsDir, '20260822160000_contract_integrity_seed.sql')
      const original = '-- already applied historical migration; immutable\\n'
      writeFileSync(historicalMigration, original)

      const defaultOutput = execFileSync('python3', [generator], { cwd: tempRoot, encoding: 'utf8' })
      expect(defaultOutput).toContain('integrity seed unchanged')
      expect(existsSync(join(contractDir, 'production_contract.json'))).toBe(true)
      expect(readFileSync(historicalMigration, 'utf8')).toBe(original)

      const reviewOutput = execFileSync('python3', [generator, '--emit-integrity-seed'], { cwd: tempRoot, encoding: 'utf8' })
      expect(reviewOutput).toContain('wrote review-only integrity seed')
      expect(existsSync(join(contractDir, 'integrity_rules_seed.sql'))).toBe(true)
      expect(readFileSync(historicalMigration, 'utf8')).toBe(original)
    } finally {
      rmSync(tempRoot, { recursive: true, force: true })
    }
  })

  it('a signature-scoped DROP removes only that overload from the manifest', () => {
    // transition_demand legitimately has two overloads. A DROP naming one of
    // them must not erase the other — doing so erased a definition that is
    // still present in the chain (track_event was silently dropped this way).
    const sigs = CONTRACT.functions['transition_demand']
    expect(sigs.length).toBe(2)
    const joined = sigs.join(' | ')
    expect(joined).toContain('p_entity text')
    expect(joined).toContain('p_new_status')

    const gen = readFileSync(
      resolve(root, 'scripts/generate_contract_manifest.py'),
      'utf8',
    )
    // The generator must distinguish a bare DROP (all overloads) from a
    // signature-scoped DROP (one overload).
    expect(gen).toContain('iter_drop_defs')
    expect(gen).toMatch(/if signature is None:[\s\S]{0,160}functions\.pop\(name, None\)/)
    expect(gen).toMatch(/signature is not None|else:/)
  })
})
