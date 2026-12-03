import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const migrationPath = resolve(
  process.cwd(),
  'supabase/migrations/20261203190000_customer_one_welcome_email.sql',
)

describe('customer welcome email production contract', () => {
  it('seeds the canonical welcome template without relying on an absent legacy seed', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toMatch(/INSERT INTO public\.transactional_email_templates/i)
    expect(migration).toMatch(/'welcome'/)
    expect(migration).toMatch(/ON CONFLICT\s*\(key\)/i)
  })

  it('authenticates email fan-out with the Vault cron secret', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toMatch(/vault\.decrypted_secrets/)
    expect(migration).toMatch(/'x-cron-secret'/)
    expect(migration).not.toMatch(/app\.avenize_service_key/)
  })
})
