import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const capture = readFileSync(resolve(process.cwd(), 'src/pages/MeetingCapture.tsx'), 'utf8')

describe('MeetingCapture tenant and upload security contract', () => {
  it('hydrates the selected business and resolves a staff identity inside it', () => {
    expect(capture).toContain('useActiveBusinessId(staff)')
    expect(capture).toContain(".eq('id',meetingId).eq('business_id',businessId)")
    expect(capture).toContain(".eq('user_id',staff.user_id).eq('business_id',businessId)")
    expect(capture).toContain(".or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true')")
    expect(capture).toContain('if(generation!==loadGenerationRef.current)return')
  })

  it('creates a pending metadata row before the private storage upload', () => {
    const insert = capture.indexOf("supabase.from('meeting_captures').insert(", capture.indexOf('const addAttachment='))
    const upload = capture.indexOf("supabase.storage.from('meeting-captures').upload(", insert)
    expect(insert).toBeGreaterThan(-1)
    expect(upload).toBeGreaterThan(insert)
    expect(capture.slice(insert, upload)).toContain("processing_status:'pending'")
    expect(capture.slice(upload, upload + 220)).toContain('upsert:false')
  })

  it('removes the pending object and metadata row when storage upload fails', () => {
    const upload = capture.indexOf("supabase.storage.from('meeting-captures').upload(", capture.indexOf('const addAttachment='))
    const failure = capture.indexOf('if(up)', upload)
    expect(failure).toBeGreaterThan(upload)
    expect(capture.slice(failure, failure + 350)).toContain("storage.from('meeting-captures').remove([path])")
    expect(capture.slice(failure, failure + 350)).toContain("from('meeting_captures').delete().eq('id',data.id)")
  })

  it('keeps meeting recordings bounded and normalizes their MIME type', () => {
    expect(capture).toContain('blob.size>50*1024*1024')
    expect(capture).toContain("contentType:resolvedMime.split(';',1)[0].trim().toLowerCase()")
    expect(capture).toContain("p_meeting_id:meeting.id,p_capture_id:null,p_media_type:'recording'")
  })
})
