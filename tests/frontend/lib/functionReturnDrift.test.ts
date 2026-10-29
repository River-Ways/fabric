import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, cpSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

/**
 * Guards `scripts/check_function_return_drift.py`.
 *
 * The defect this covers is subtle and was invisible to every existing gate:
 * `can_access_module(uuid,text)` is `jsonb` on live but `TABLE(...)` in the
 * committed chain. Same name, same identity arguments, DIFFERENT return type.
 * PostgreSQL's `CREATE OR REPLACE` cannot change a return type, so the chain
 * cannot apply -- yet the production contract manifest records only names and
 * identity arguments, so it reported the function as present and healthy.
 *
 * These tests assert the checker's SEMANTICS, not its implementation:
 *   - it FIRES on a return-type change with no DROP (the real defect);
 *   - it does NOT fire when a DROP precedes the change (legitimate pattern);
 *   - it does NOT fire on the real committed chain (no false positives).
 *
 * The second and third cases matter as much as the first: an earlier draft of
 * the checker reported 24 conflicts, then 5, of which all were false positives
 * caused by (a) parameter names being compared as if part of function
 * identity, (b) multi-word types losing their first token, and (c) an
 * off-by-one in the balanced-paren reader. A gate that cries wolf is ignored,
 * so the no-false-positive cases are load-bearing.
 */

const ROOT = resolve(__dirname, '../../..')
const CHECKER = join(ROOT, 'scripts', 'check_function_return_drift.py')

function runChecker(migrationDir: string): { code: number; out: string } {
  const script = `
import importlib.util, pathlib, sys
spec = importlib.util.spec_from_file_location('c', ${JSON.stringify(CHECKER)})
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
conflicts = m.collect(pathlib.Path(${JSON.stringify(migrationDir)}))
for (name, sig), rets in sorted(conflicts.items()):
    print(f"{name}({sig}) :: {sorted(rets)}")
sys.exit(1 if conflicts else 0)
`
  try {
    const out = execFileSync('python3', ['-c', script], { encoding: 'utf8' })
    return { code: 0, out }
  } catch (err: any) {
    return { code: err.status ?? 1, out: String(err.stdout ?? '') }
  }
}

function withMigrations(files: Record<string, string>, fn: (dir: string) => void) {
  const dir = mkdtempSync(join(tmpdir(), 'rtdrift-'))
  const mig = join(dir, 'migrations')
  mkdirSync(mig)
  for (const [name, body] of Object.entries(files)) {
    writeFileSync(join(mig, name), body)
  }
  try {
    fn(mig)
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
}

describe('function return-type drift gate', () => {
  it('fires when a return type changes with no DROP FUNCTION', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
RETURNS TABLE(can_access boolean, entitled boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => {
        const r = runChecker(dir)
        expect(r.code).toBe(1)
        expect(r.out).toContain('can_access_module')
        expect(r.out).toContain('jsonb')
      }
    )
  })

  it('does NOT fire when a DROP precedes the return-type change', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
RETURNS TABLE(can_access boolean, entitled boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `DROP FUNCTION IF EXISTS public.can_access_module(uuid, text);
CREATE OR REPLACE FUNCTION public.can_access_module(p_business_id uuid, p_module_key text)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('does NOT fire when the DROP omits parameter names (PostgreSQL identity is types-only)', () => {
    // `get_quote_by_token(text)` and `get_quote_by_token(p_token text)` are the
    // SAME function. Comparing name-bearing signatures made the DROP look like
    // it did not clear the old definition, producing a false conflict.
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.get_quote_by_token(p_token text)
RETURNS setof public.quotes AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `DROP FUNCTION IF EXISTS public.get_quote_by_token(text);
CREATE FUNCTION public.get_quote_by_token(p_token text)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('does NOT fire when a multi-word type is used in both DROP and CREATE', () => {
    // `timestamp with time zone` contains no parameter name. An earlier version
    // stripped its first token, so the keys stopped matching.
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.get_events_in_range(p_business_id uuid, p_start_date timestamptz, p_end_date timestamptz)
RETURNS TABLE(id uuid) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `DROP FUNCTION IF EXISTS public.get_events_in_range(uuid, timestamp with time zone, timestamp with time zone);
CREATE FUNCTION public.get_events_in_range(p_business_id uuid, p_start_date TIMESTAMPTZ, p_end_date TIMESTAMPTZ)
RETURNS TABLE(id uuid, title text) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('does NOT fire on the real committed migration chain', () => {
    const r = runChecker(join(ROOT, 'supabase', 'migrations'))
    expect(r.code, `false positives reported:\n${r.out}`).toBe(0)
  })

  it('treats a schema-qualified type as identical to the bare type', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f()
RETURNS setof public.quotes AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f()
RETURNS setof quotes AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('does not confuse function attributes with the return type', () => {
    // SECURITY DEFINER / SET search_path / STABLE are not part of the return
    // type. Including them produced pure-noise diffs.
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f()
RETURNS uuid AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f()
RETURNS uuid SECURITY DEFINER SET search_path = public STABLE AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  // --- adversarial parsing cases (added during independent verification) ---

  it('is not fooled by a nested DEFAULT expression', () => {
    // A naive `[^)]*` reader truncates the argument list at the first ')' inside
    // `date_trunc('month', now())`, which would mis-parse every later statement.
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_d date DEFAULT date_trunc('month', now())::date)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_d date DEFAULT date_trunc('month', now())::date)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('handles a quoted string containing a paren without breaking', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_note text DEFAULT 'a ) b')
RETURNS TABLE(a boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_note text DEFAULT 'a ) b')
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => {
        // The paren inside the string literal must not be treated as the end of
        // the argument list; the return-type change is still real.
        const r = runChecker(dir)
        expect(r.code).toBe(1)
        expect(r.out).toContain('jsonb')
      }
    )
  })

  it('handles a quoted string containing a comma', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_note text DEFAULT 'x, y')
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_note text DEFAULT 'x, y')
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('treats a bare DROP FUNCTION as clearing every overload', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_a uuid)
RETURNS TABLE(a boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `DROP FUNCTION IF EXISTS public.f;
CREATE FUNCTION public.f(p_a uuid)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })

  it('a signature-scoped DROP does NOT clear a different overload', () => {
    // f(uuid) keeps its TABLE return; f(text) is dropped. Redefining f(uuid) as
    // jsonb is still a genuine conflict and must be caught -- this is the case
    // that distinguishes a correct implementation from a name-only one.
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_a uuid)
RETURNS TABLE(a boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;
CREATE FUNCTION public.f(p_b text)
RETURNS TABLE(b boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `DROP FUNCTION IF EXISTS public.f(text);
CREATE FUNCTION public.f(p_a uuid)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(1)
    )
  })

  it('distinguishes an array return type from a scalar', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_a uuid)
RETURNS text[] AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_a uuid)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(1)
    )
  })

  it('distinguishes SETOF <table> from TABLE(...)', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_a uuid)
RETURNS TABLE(a boolean) AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_a uuid)
RETURNS setof quotes AS $$ BEGIN END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(1)
    )
  })

  it('does not fire when an identical return type is re-declared', () => {
    withMigrations(
      {
        '001_a.sql': `CREATE FUNCTION public.f(p_a uuid)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
        '002_b.sql': `CREATE OR REPLACE FUNCTION public.f(p_a uuid)
RETURNS jsonb AS $$ BEGIN RETURN '{}'::jsonb; END; $$ LANGUAGE plpgsql;`,
      },
      (dir) => expect(runChecker(dir).code).toBe(0)
    )
  })
})
