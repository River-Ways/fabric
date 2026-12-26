import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const script = readFileSync(
  fileURLToPath(new URL('../../scripts/e2e-production.sh', import.meta.url)),
  'utf8',
)

describe('production E2E cleanup safety', () => {
  const cleanup = script.match(/cleanup\(\)\{([\s\S]*?)\n\}/)?.[1] ?? ''

  it('deletes a business only when this run created a disposable business', () => {
    expect(script).toContain('CREATED_BUSINESS=0')
    expect(cleanup).toMatch(/CREATED_BUSINESS" = "1"[\s\S]*?DELETE "\$BASE\/rest\/v1\/businesses/)
    expect(script).toMatch(/if \[ -n "\$DISPOSABLE_USER" \]; then[\s\S]*?CREATED_BUSINESS=1[\s\S]*?create_business_and_owner/)
  })

  it('never treats a dedicated E2E account business as disposable', () => {
    expect(cleanup).toContain('if [ "$CREATED_BUSINESS" = "1" ]')
    expect(cleanup).toContain('if [ -n "$DISPOSABLE_USER" ] && [ -n "$SERVICE_KEY" ]')
  })

  it('initializes the timestamp before either dedicated or disposable account path', () => {
    const stamp = script.indexOf('STAMP=$(date +%s)')
    const accountBranch = script.indexOf('if [ -z "$EMAIL" ] || [ -z "$PASSWORD" ]; then\n  EMAIL=')
    expect(stamp).toBeGreaterThanOrEqual(0)
    expect(accountBranch).toBeGreaterThan(stamp)
    expect(script.match(/STAMP=\$\(date \+%s\)/g)).toHaveLength(1)
  })
})
