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
  ].join(String.fromCharCode(10))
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
    // The generator must distinguish a bare DROP (all overloads) from a
    // signature-scoped DROP (one overload).
    expect(gen).toContain('iter_drop_defs')
    expect(gen).toMatch(/if signature is None:[\s\S]{0,160}functions\.pop\(name, None\)/)
    expect(gen).toMatch(/signature is not None|else:/)
  })
  it('classifies security controls per function instead of per migration file', () => {
    const generator = resolve(root, 'scripts/generate_contract_manifest.py')
    const script = [
      'import importlib.util, json',
      `spec = importlib.util.spec_from_file_location("generator", ${JSON.stringify(generator)})`,
      'm = importlib.util.module_from_spec(spec)',
      'spec.loader.exec_module(m)',
      'migration = """',
      'CREATE OR REPLACE FUNCTION public.safe_helper() RETURNS void LANGUAGE plpgsql AS $$ BEGIN NULL; END; $$;',
      'CREATE OR REPLACE FUNCTION public.protected_helper() RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $ BEGIN NULL; END; $;',
      'CREATE OR REPLACE FUNCTION public.protected_after_body() RETURNS void AS $body$ BEGIN NULL; END; $body$ LANGUAGE plpgsql SECURITY DEFINER;',
      'REVOKE EXECUTE ON FUNCTION public.revoked_helper() FROM PUBLIC;',
      'CREATE OR REPLACE FUNCTION public.revoked_helper() RETURNS void LANGUAGE sql AS $ SELECT; $;',
      'REVOKE ALL PRIVILEGES ON FUNCTION public.revoked_all_helper() FROM PUBLIC;',
      'CREATE OR REPLACE FUNCTION public.revoked_all_helper() RETURNS void LANGUAGE sql AS $ SELECT; $;',
      '"""',
      'print(json.dumps({',
      '  "safe": m.is_security_sensitive("safe_helper", "function", migration),',
      '  "protected": m.is_security_sensitive("protected_helper", "function", migration),',
      '  "protected_after_body": m.is_security_sensitive("protected_after_body", "function", migration),',
      '  "revoked": m.is_security_sensitive("revoked_helper", "function", migration),',
      '  "revoked_all": m.is_security_sensitive("revoked_all_helper", "function", migration),',
      '}))',
    ].join(String.fromCharCode(10))
    const result = JSON.parse(execFileSync('python3', ['-c', script], { encoding: 'utf8' }))
    expect(result).toEqual({
      safe: false,
      protected: true,
      protected_after_body: true,
      revoked: true,
      revoked_all: true,
    })
  })

  it('refreshes rule severity and repair classification on contract upsert', () => {
    const gen = readFileSync(
      resolve(root, 'scripts/generate_contract_manifest.py'),
      'utf8',
    )
    expect(gen).toContain('name = excluded.name')
    expect(gen).toContain('description = excluded.description')
    expect(gen).toContain('severity = excluded.severity')
    expect(gen).toContain('auto_repair = excluded.auto_repair')
    expect(gen).toContain('repair_action = excluded.repair_action')
  })

  it('does not classify ordinary authority-ranking helpers as auth controls', () => {
    const generator = resolve(root, 'scripts/generate_contract_manifest.py')
    const script = [
      'import importlib.util, json',
      `spec = importlib.util.spec_from_file_location("generator", ${JSON.stringify(generator)})`,
      'm = importlib.util.module_from_spec(spec)',
      'spec.loader.exec_module(m)',
      'names = ["action_authority_rung_rank", "check_auth_rate_limit", "is_authorized_user"]',
      'print(json.dumps({name: m.is_security_sensitive(name, "function", "") for name in names}))',
    ].join(String.fromCharCode(10))
    const result = JSON.parse(execFileSync('python3', ['-c', script], { encoding: 'utf8' }))
    expect(result).toEqual({
      action_authority_rung_rank: false,
      check_auth_rate_limit: true,
      is_authorized_user: true,
    })
  })

  it('keeps identity, invitation, portal, role and entitlement RPCs security-sensitive', () => {
    const generator = resolve(root, 'scripts/generate_contract_manifest.py')
    const script = [
      'import importlib.util, json',
      `spec = importlib.util.spec_from_file_location("generator", ${JSON.stringify(generator)})`,
      'm = importlib.util.module_from_spec(spec)',
      'spec.loader.exec_module(m)',
      'names = ["update_sso_session", "validate_invite_token", "verify_portal_session", "provision_sso_user", "user_is_admin", "user_in_business", "can_access_module", "sync_entitlement_from_subscription", "record_otp_verification", "verify_custom_domain", "set_active_role"]',
      'print(json.dumps({name: m.is_security_sensitive(name, "function", "") for name in names}))',
    ].join(String.fromCharCode(10))
    const result = JSON.parse(execFileSync('python3', ['-c', script], { encoding: 'utf8' }))
    expect(Object.values(result).every(Boolean)).toBe(true)
  })


})
