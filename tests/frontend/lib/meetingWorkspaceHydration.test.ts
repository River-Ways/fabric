import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const meetings = readFileSync(resolve(process.cwd(), 'src/pages/Meetings.tsx'), 'utf8')

describe('Meetings respects active workspace hydration', () => {
  it('does not fall back to the ambient staff business while selection is restoring', () => {
    expect(meetings).toContain('businessLoading?null:(activeBusinessId??staff?.business_id??null)')
    expect(meetings).toContain('if(businessLoading){setLoading(true);return}')
    expect(meetings).toContain('[businessId,businessLoading,staff?.user_id,showToast]')
  })

  it('keeps legacy nullable active flags eligible for meeting participants and the current staff identity', () => {
    expect(meetings).toContain(".or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true')")
    expect(meetings).not.toContain(".eq('active',true).eq('is_active',true)")
  })

  it('requires a staff membership resolved in the selected business before creation', () => {
    expect(meetings).toContain('if(!businessId||!activeStaffId||!form.title.trim())')
    expect(meetings).toContain(".eq('business_id',businessId).eq('user_id',staff.user_id)")
  })

  it('does not let a late create response write details into a switched workspace', () => {
    expect(meetings).toContain('if(businessIdRef.current!==businessId)return')
    expect(meetings).toContain(".eq('id',mid).eq('business_id',businessId)")
  })
})
