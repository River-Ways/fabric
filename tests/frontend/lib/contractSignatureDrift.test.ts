import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, resolve } from 'node:path'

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
    // The generator must distinguish a bare DROP (retires every overload) from
    // a signature-scoped DROP (retires one overload), and must apply function
    // DDL in document order so a DROP-then-CREATE file does not re-add the
    // retired overload.
    expect(gen).toContain('iter_ddl_events')
    expect(gen).toContain('iter_drop_defs')
    expect(gen).toMatch(/if raw_args is None:[\s\S]{0,120}functions\.pop\(name, None\)/)
    expect(gen).toContain('signature_type_only')
  })

  it('a DROP naming argument TYPES retires the matching named signature', () => {
    // `DROP FUNCTION get_invite_info(TEXT)` names types only, while a CREATE is
    // recorded as 'name type'. Comparing the two literally never matched, so
    // every retired overload stayed in the manifest — and a live match against
    // a stale overload is what masked real signature drift. The helper must map
    // an unnamed arg to its own type.
    const script = [
      'import importlib.util, json',
      `spec = importlib.util.spec_from_file_location("g", ${JSON.stringify(resolve(root, 'scripts/generate_contract_manifest.py'))})`,
      'm = importlib.util.module_from_spec(spec)',
      'spec.loader.exec_module(m)',
      'print(json.dumps({',
      '  "unnamed": m.signature_type_only("TEXT"),',
      '  "named": m.signature_type_only("p_token text"),',
      '  "mixed": m.signature_type_only("p_raw_key TEXT, INET"),',
      '  "empty": m.signature_type_only(""),',
      '}))',
    ].join('\n')
    const out = execFileSync('python3', ['-c', script], { encoding: 'utf8' })
    const got = JSON.parse(out) as Record<string, string>
    expect(got.unnamed).toBe('text')
    expect(got.named).toBe('text')
    expect(got.mixed).toBe('text, inet')
    expect(got.empty).toBe('')
  })

  it('a function absent from the chain is not recorded in the manifest', () => {
    // track_event is dropped by 111_analytics_events_reconciliation and never
    // re-created; a bare DROP FUNCTION must retire every overload of the name.
    expect(CONTRACT.functions['track_event']).toBeUndefined()
    // get_my_channels(uuid) is dropped by the onboarding chain repair; only the
    // no-arg definition remains.
    expect(CONTRACT.functions['get_my_channels']).toEqual([''])
  })

  it('the verifier surfaces a partially-deployed overload set', () => {
    // A function that resolves under SOME recorded overloads but misses on
    // others must not be reported as fully healthy: the frontend calls one
    // specific overload, so a partial deployment breaks it while a
    // presence-on-first-hit check still passes.
    const src = readFileSync(VERIFIER, 'utf8')
    expect(src).toContain('OVERLOAD_PARTIAL')
    expect(src).toMatch(/if resolved and missing:/)
    // A hint raised by one missing candidate must not override a candidate that
    // already resolved — that produced false drift on the no-arg overload.
    expect(src).toMatch(/if live_params is not None and not resolved:/)
  })
})
