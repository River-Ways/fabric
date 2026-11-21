import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/ask-avenize/index.ts', 'utf8')

describe('Sarah entity search uses the resolved selected business', () => {
  it('passes the verified business identity into the reasoning helper', () => {
    expect(source).toContain('async function reason(q:string,ctx:Ctx,userClient:any,businessId:string)')
    expect(source).toContain('reason(q,ctx,userClient,staff.business_id)')
  })

  it('does not reference the request-handler staff variable inside the helper', () => {
    const helper = source.slice(source.indexOf('async function reason'), source.indexOf('Deno.serve'))
    expect(helper).toContain("p_business_id: businessId")
    expect(helper).not.toContain('staff.business_id')
  })
})
