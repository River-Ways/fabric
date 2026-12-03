import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const migrationPath = resolve(
  process.cwd(),
  'supabase/migrations/20261203190000_customer_one_welcome_email.sql',
)
const onboardingPath = resolve(process.cwd(), 'src/lib/onboarding.ts')

describe('customer welcome email production contract', () => {
  it('seeds the canonical welcome template idempotently', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toMatch(/INSERT INTO public\.transactional_email_templates/i)
    expect(migration).toMatch(/'welcome'/)
    expect(migration).toMatch(/ON CONFLICT\s*\(key\)/i)
  })

  it('authenticates event fan-out with the Vault cron secret and fails closed', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    // Ignore explanatory SQL comments: they may name the retired mechanism
    // while documenting why it was removed. Assertions apply to executable SQL.
    const executableSql = migration.replace(/^\s*--.*$/gm, '')
    expect(executableSql).toMatch(/vault\.decrypted_secrets/)
    expect(executableSql).toMatch(/'x-cron-secret'/)
    expect(executableSql).toMatch(/IF v_cron_secret IS NULL THEN\s+RETURN NEW/i)
    expect(executableSql).not.toContain('app.avenize_service_key')
    expect(executableSql).not.toMatch(/current_setting\(['"]app\.avenize_edge_url/)
    expect(executableSql).toContain("v_edge_url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/email-service'")
    expect(executableSql).toMatch(/REVOKE ALL ON FUNCTION public\.fanout_email_event\(\) FROM PUBLIC, anon, authenticated/i)
  })

  it('queues welcome email from the canonical business-creation path', () => {
    const onboarding = readFileSync(onboardingPath, 'utf8')
    expect(onboarding).toMatch(/from ['"]\.\/onboardingEmail['"]/)
    expect(onboarding).not.toMatch(/supabase\.auth\.getUser\(\)/)
    expect(onboarding).not.toMatch(/email_confirmed_at|owner\.confirmed_at/)
    expect(onboarding).toMatch(/supabase\.rpc\(['"]queue_owner_welcome_email['"]/)
    expect(onboarding).not.toMatch(/supabase\.rpc\(['"]queue_email['"]/)
    expect(onboarding).toMatch(/queueWelcomeEmail\(/)
  })
})
