import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { quoteShareUrl, quoteIsShareable, describeTransition } from '../../../src/lib/demand'

const root = resolve(__dirname, '../../..')
const read = (p: string) => readFileSync(resolve(root, p), 'utf8')

const TOKEN = 'a'.repeat(48)

describe('customer quote link', () => {
  it('builds the public portal url from the share token', () => {
    expect(quoteShareUrl(TOKEN, 'https://avenize.example')).toBe(`https://avenize.example/quote/${TOKEN}`)
  })

  it('does not double the slash when the origin ends with one', () => {
    expect(quoteShareUrl(TOKEN, 'https://avenize.example/')).toBe(`https://avenize.example/quote/${TOKEN}`)
  })

  it('refuses a missing or unusable token instead of producing a dead link', () => {
    expect(quoteShareUrl(null, 'https://a.test')).toBeNull()
    expect(quoteShareUrl('', 'https://a.test')).toBeNull()
    expect(quoteShareUrl('short', 'https://a.test')).toBeNull()
  })

  it('trims a token that arrives padded', () => {
    expect(quoteShareUrl(`  ${TOKEN}  `, 'https://a.test')).toBe(`https://a.test/quote/${TOKEN}`)
  })
})

describe('when a quote can be handed to a customer', () => {
  it('is shareable only once it has been sent', () => {
    expect(quoteIsShareable('sent')).toBe(true)
    expect(quoteIsShareable('viewed')).toBe(true)
  })

  it('is not shareable before sending or after it is settled', () => {
    for (const status of ['draft', 'accepted', 'rejected', 'expired', 'converted'] as const) {
      expect(quoteIsShareable(status)).toBe(false)
    }
  })
})

describe('transition feedback', () => {
  it('tells the operator to share the link when a quote is sent', () => {
    const fb = describeTransition('quote', 'sent', true)
    expect(fb.ok).toBe(true)
    expect(fb.message).toContain('customer link')
  })

  it('states the failure instead of staying silent when the move is refused', () => {
    const fb = describeTransition('quote', 'sent', false)
    expect(fb.ok).toBe(false)
    expect(fb.message.toLowerCase()).toContain('could not send')
  })

  it('never claims success for a refused request or order transition', () => {
    for (const entity of ['request', 'order'] as const) {
      const fb = describeTransition(entity, 'fulfilled', false)
      expect(fb.ok).toBe(false)
      expect(fb.message.toLowerCase()).toContain('could not move')
    }
  })
})

describe('the operator can reach the customer (guard)', () => {
  it('the lead action centre renders a share control from the token', () => {
    const src = read('src/components/DemandActionCentre.tsx')
    expect(src).toContain('quoteShareUrl')
    expect(src).toContain('Copy customer link')
    expect(src).toContain('describeTransition')
  })

  it('the portal reports a refused response instead of leaving the button inert', () => {
    const src = read('src/pages/QuotePortal.tsx')
    expect(src).toContain('if (!ok)')
    expect(src).toContain('setProblem')
    expect(src).toContain('role="alert"')
  })
})

describe('public lead intake (guard)', () => {
  it('the public form goes through the intake RPC, not a table write', () => {
    const src = read('src/pages/LeadCapture.tsx')
    expect(src).toContain("rpc('submit_public_lead'")
    expect(src).not.toContain(".from('leads')")
  })

  it('the intake RPC is granted to anon and sets lifecycle columns itself', () => {
    const sql = read('supabase/migrations/20261222200000_public_lead_intake.sql')
    expect(sql).toContain('grant execute on function public.submit_public_lead')
    expect(sql).toContain('to anon, authenticated')
    // the caller cannot supply status/timestamps: they are written here
    expect(sql).toContain("'new', null, null, null, now()")
    expect(sql).not.toContain('p_status')
  })

  it('anon still holds no direct insert on leads', () => {
    const sql = read('supabase/migrations/20261222190000_crm_tenant_ownership_integrity.sql')
    expect(sql).toContain('create policy leads_business_insert on public.leads')
    expect(sql).toContain('for insert to authenticated')
  })
})
