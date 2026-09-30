import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

describe('ASAL-5 repository security contracts', () => {
  it('has no executable inline browser bootstrap or inline style in the root document', () => {
    const html = read('index.html')
    expect(html).not.toMatch(/<style[\s>]/i)
    expect(html).not.toMatch(/<script(?![^>]*type=["']application\/ld\+json["'])[^>]*>[\s\S]*?<\/script>/i)
  })

  it('does not write browser cookies from application source', () => {
    const files = ['src/main.tsx','src/App.tsx','src/lib/supabase.ts']
    for (const file of files) if (fs.existsSync(file)) expect(read(file)).not.toMatch(/document\.cookie\s*=/)
  })

  it('does not expose private provider secrets through client source', () => {
    const source = fs.readdirSync('src/lib').map(f => read('src/lib/' + f)).join('\n')
    for (const name of ['SUPABASE_SERVICE_ROLE_KEY','PAYSTACK_SECRET_KEY','RESEND_API_KEY','OPENAI_API_KEY','PADDLE_API_KEY']) {
      expect(source).not.toContain('import.meta.env.' + name)
    }
  })

  it('uses strict executable-script CSP', () => {
    expect(read('vercel.json')).not.toMatch(/script-src[^\n]*unsafe-inline/)
    expect(read('cloudflare/worker.ts')).not.toMatch(/script-src[^\n]*unsafe-inline/)
  })

  it('keeps the payment-plan mapping service-only and meeting captures private/bounded', () => {
    const migration = fs.readdirSync('supabase/migrations').find(f => f.includes('asal5_security_surface'))
    expect(migration).toBeTruthy()
    const sql = read('supabase/migrations/' + migration)
    expect(sql).toContain('paystack_plan_mappings')
    expect(sql).toContain('USING (false)')
    expect(sql).toContain("WHERE id='meeting-captures'")
    expect(sql).toContain('52428800')
  })

  it('has AI execution security constitution and authorization boundary documentation', () => {
    expect(read('docs/security/AI_SECURITY_CONSTITUTION.md')).toContain('never an authorization mechanism')
    const threat = read('docs/security/THREAT_MODEL_ASAL5.md')
    expect(threat).toContain('cross-tenant access')
    expect(threat).toContain('payment')
  })

  it('keeps SECURITY DEFINER inventory and attack matrix in the repository', () => {
    expect(read('supabase/security/SECURITY_DEFINER_INVENTORY.md')).toContain('SECURITY DEFINER')
    expect(read('supabase/security/RPC_ATTACK_MATRIX.md')).toContain('SECURITY DEFINER')
  })
})
