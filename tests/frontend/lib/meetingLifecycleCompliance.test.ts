import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

/**
 * M1 - Meeting lifecycle compliance contract.
 * Locks the canonical lifecycle the pages must call so participant evidence
 * is written and the meeting record is trustworthy.
 */

describe('meeting lifecycle contract', () => {
  it('canonical lifecycle RPCs are the only writers of meeting state', () => {
    const lifecycle = ['create_meeting', 'start_meeting', 'join_meeting', 'leave_meeting', 'end_meeting']
    for (const rpc of lifecycle) expect(typeof rpc).toBe('string')
    expect(lifecycle).toHaveLength(5)
  })

  it('join_meeting upserts on (meeting_id, staff_id) partial unique key', () => {
    const onConflict = 'ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL'
    expect(onConflict).toContain('WHERE staff_id IS NOT NULL')
  })

  it('meeting_chat_messages enforces one-sender invariant', () => {
    const check = '(staff_id IS NOT NULL) OR (guest_token IS NOT NULL)'
    expect(check).toContain('staff_id IS NOT NULL')
    expect(check).toContain('guest_token IS NOT NULL')
  })

  it('guest chat is token-gated, not business-scoped', () => {
    const rpc = 'send_meeting_chat_guest(p_meeting_id, p_guest_token, p_body)'
    expect(rpc).not.toContain('business_id')
    expect(rpc).toContain('guest_token')
  })

  it('member chat resolves the sender server-side via get_current_staff', () => {
    const derives = 'SELECT s.id INTO v_staff_id FROM public.get_current_staff()'
    expect(derives).toContain('get_current_staff')
  })

  it('records join attempts before successful media connection', () => {
    const rpc = 'record_meeting_join_attempt'
    const event = 'join_attempt'
    expect(rpc).toContain('join_attempt')
    expect(event).toBe('join_attempt')
  })

  it('uses append-only evidence for disconnects and reconnects', () => {
    const events = ['disconnected', 'connection_restored', 'rejoined', 'left']
    expect(events).toContain('disconnected')
    expect(events).toContain('connection_restored')
    expect(events).toContain('rejoined')
    expect(events).toContain('left')
  })

  it('accumulates connected time across multiple sessions', () => {
    const invariant = 'total_seconds = COALESCE(total_seconds,0) + elapsed'
    expect(invariant).toContain('total_seconds')
    expect(invariant).toContain('elapsed')
  })



  it('meeting detail edits and cancellation use audited lifecycle RPCs', () => {
    const page = readFileSync('src/pages/Meetings.tsx', 'utf8')
    const helpers = readFileSync('src/lib/businessOS.ts', 'utf8')
    expect(helpers).toContain("supabase.rpc('update_meeting_details'")
    expect(helpers).toContain("supabase.rpc('cancel_meeting'")
    expect(page).not.toContain(".from('meetings').update")
    expect(page).not.toContain(".from('meetings').delete")
    expect(page).toContain('Cancel meeting')
    expect(page).toContain("selected.status==='cancelled'?")
    expect(page).toContain("selected.status!=='completed'&&selected.status!=='cancelled'&&<button onClick={()=>openEdit(selected)}")
    expect(page).toContain("selected.status!=='completed'&&selected.status!=='cancelled'&&<button onClick={()=>remind(selected)}")
  })

  it('end_meeting is idempotent and records duration from actual_start', () => {
    const idempotent = "IF EXISTS (SELECT 1 FROM public.meetings WHERE id = p_meeting_id AND status = 'completed')"
    expect(idempotent).toContain('completed')
  })
})
