import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../..')

/**
 * Billing records are financial data. 042_push_subscriptions.sql gates reads on
 * `business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())`,
 * which has no active-status predicate, so a deactivated staff row keeps reading
 * every subscription, payment and invoice. The guard that replaced it was
 * committed to main in 012e810c and reverted at 4c2f8565, and nothing re-applied
 * it. These tests keep that repair from being reverted a second time.
 */
function runChecker(migrationsDir?: string): { code: number; out: string } {
  const args = ['scripts/check_billing_read_policies.py']
  if (migrationsDir) args.push('--migrations-dir', migrationsDir)
  try {
    const out = execFileSync('python3', args, { cwd: ROOT, encoding: 'utf8', timeout: 60_000 })
    return { code: 0, out }
  } catch (error: unknown) {
    const failure = error as { status?: number; stdout?: string; stderr?: string }
    return { code: failure.status ?? 1, out: `${failure.stdout ?? ''}${failure.stderr ?? ''}` }
  }
}

describe('billing read policies require active staff membership', () => {
  it('every billing SELECT policy resolves membership through get_current_staff()', () => {
    const { code, out } = runChecker()
    expect(out).not.toMatch(/does not resolve membership/)
    expect(code).toBe(0)
  })

  it('refuses a tree whose billing policy still trusts user_id alone', () => {
    const scratch = mkdtempSync(resolve(tmpdir(), 'billing-read-'))
    try {
      const migrations = resolve(scratch, 'supabase', 'migrations')
      mkdirSync(migrations, { recursive: true })
      writeFileSync(
        resolve(migrations, '042_push_subscriptions.sql'),
        [
          'CREATE OR REPLACE FUNCTION public.get_current_staff()',
          'RETURNS TABLE(id uuid, business_id uuid, role text)',
          'LANGUAGE sql SECURITY DEFINER AS $fn
      const { code, out } = runChecker(migrations)
      expect(code).toBe(1)
      expect(out).toContain('does not resolve membership')
    } finally {
      rmSync(scratch, { recursive: true, force: true })
    }
  })

  it('its own adversarial fixtures behave', () => {
    const out = execFileSync('python3', ['scripts/check_billing_read_policies.py', '--self-test'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 60_000,
    })
    expect(out).not.toContain('[WRONG]')
    expect(out).toMatch(/self-test: 12\/12 fixtures behaved/)
  })
})
,
          '  SELECT s.id, s.business_id, s.role FROM public.staff s',
          '  WHERE s.user_id = auth.uid()',
          '    AND COALESCE(s.is_active, true)',
          '    AND COALESCE(s.active, true);',
          '$fn$;',
          '',
          'CREATE POLICY business_subscriptions_select_active_members',
          '  ON public.business_subscriptions FOR SELECT TO authenticated',
          '  USING (EXISTS (SELECT 1 FROM public.get_current_staff() AS current_staff',
          '    WHERE current_staff.business_id = business_subscriptions.business_id));',
          '',
          'CREATE POLICY subscription_payments_select_active_members',
          '  ON public.subscription_payments FOR SELECT TO authenticated',
          '  USING (EXISTS (SELECT 1 FROM public.get_current_staff() AS current_staff',
          '    WHERE current_staff.business_id = subscription_payments.business_id));',
          '',
          'CREATE POLICY "Staff can read own invoices"',
          '  ON public.subscription_invoices FOR SELECT TO authenticated',
          '  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));',
          '',
        ].join('\n'),
      )
      const { code, out } = runChecker(migrations)
      expect(code).toBe(1)
      expect(out).toContain('does not resolve membership')
    } finally {
      rmSync(scratch, { recursive: true, force: true })
    }
  })

  it('its own adversarial fixtures behave', () => {
    const out = execFileSync('python3', ['scripts/check_billing_read_policies.py', '--self-test'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 60_000,
    })
    expect(out).not.toContain('[WRONG]')
    expect(out).toMatch(/self-test: 12\/12 fixtures behaved/)
  })
})
