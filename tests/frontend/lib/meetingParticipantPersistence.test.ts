import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const meetings = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')
const create = meetings.slice(
  meetings.indexOf('const create=async()=>'),
  meetings.indexOf('const update=async()=>'),
)

describe('meeting participant invitation persistence', () => {
  it('does not notify or display an attendee when the participant row failed to persist', () => {
    expect(create).toContain('const invited=await inviteMeetingParticipant(mid,a.id)')
    expect(create).toMatch(/if\(!invited\)\{inviteFailures\+\+;continue\}/)
    expect(create.indexOf('if(!invited)')).toBeLessThan(
      create.indexOf("from('notifications').insert"),
    )
    expect(create).toContain('invitedAttendees.push(a)')
    expect(create).toContain('attendees:invitedAttendees')
    expect(create).not.toContain('attendees:invitees')
  })

  it('reports participant persistence failures separately from notification failures', () => {
    expect(create).toContain('if(inviteFailures)warnings.push(')
    expect(create).toContain('if(unnotified)warnings.push(')
    expect(create).toContain('else await load()')
  })
})

const businessOS = readFileSync(resolve(root, 'src/lib/businessOS.ts'), 'utf8')
const inviteHelper = businessOS.slice(
  businessOS.indexOf('export async function inviteMeetingParticipant'),
  businessOS.indexOf('export async function fetchMeetingEvidence'),
)

describe('meeting invitation evidence contract', () => {
  it('uses the atomic server RPC rather than writing participant rows directly', () => {
    expect(inviteHelper).toContain("supabase.rpc('invite_meeting_participant'")
    expect(inviteHelper).toContain('p_meeting_id: meetingId')
    expect(inviteHelper).toContain('p_staff_id: staffId')
    expect(inviteHelper).toContain('return data === true')
    expect(inviteHelper).not.toContain(".from('meeting_participants')")
  })
})


describe('meeting attendee edits reconcile the database roster', () => {
  const meetingsPage = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')
  const rosterMigration = readFileSync(
    resolve(root, 'supabase/migrations/20261117183000_meeting_attendee_roster_sync.sql'),
    'utf8',
  )

  it('loads the persisted participant roster rather than trusting the legacy attendees JSON', () => {
    const openEdit = meetingsPage.slice(meetingsPage.indexOf('const openEdit=async'))
    expect(openEdit).toContain(".from('meeting_participants').select('staff_id')")
    expect(openEdit).toContain(".in('status',['invited','joined'])")
    expect(openEdit).not.toContain(".neq('status','removed')")
    expect(openEdit).toContain(".from('staff').select('id,full_name,email')")
    expect(openEdit).not.toContain('setInvitees(m.attendees')
  })

  it('synchronizes selected attendees through the guarded RPC before notifying additions', () => {
    const update = meetingsPage.slice(meetingsPage.indexOf('const update=async'))
    expect(update).toContain("rpc('sync_meeting_participants'")
    expect(update).toContain('p_staff_ids:selectedInvitees.map(a=>a.id)')
    expect(update.indexOf("rpc('sync_meeting_participants'")).toBeLessThan(update.indexOf("from('notifications').insert"))
    expect(update).toContain('if(syncError)')
  })

  it('writes append-only invited and removed evidence while retaining active participants', () => {
    expect(rosterMigration).toContain("event_type, metadata)")
    expect(rosterMigration).toContain("'invited'")
    expect(rosterMigration).toContain("'removed'")
    expect(rosterMigration).toContain("SET status = 'removed'")
    expect(rosterMigration).toContain("SET status = 'invited'")
    expect(rosterMigration).toContain('Every participant must belong to the meeting business')
    expect(rosterMigration).toContain('Not authorized to manage meeting participants')
  })
})

 
const askAvenize = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')
const approvalLoader = askAvenize.slice(
  askAvenize.indexOf('const loadApprovals = useCallback'),
  askAvenize.indexOf('\n\n  useEffect(() => {', askAvenize.indexOf('const loadApprovals = useCallback')),
)

describe('Sarah approval inbox workspace isolation', () => {
  it('rejects stale approval responses after a newer workspace request', () => {
    expect(approvalLoader).toContain('const requestId = ++approvalsRequestId.current')
    expect(approvalLoader).toContain('if (requestId !== approvalsRequestId.current) return')
    expect(approvalLoader.indexOf('if (requestId !== approvalsRequestId.current) return')).toBeLessThan(
      approvalLoader.indexOf('setPendingApprovals((data ?? []) as PendingApproval[])'),
    )
  })

  it('invalidates pending approval reads when the chat workspace effect cleans up', () => {
    const historyEffect = askAvenize.slice(
      askAvenize.indexOf('useEffect(() => {', askAvenize.indexOf('const loadApprovals = useCallback')),
      askAvenize.indexOf('\n\n  useEffect(() => {', askAvenize.indexOf('const loadApprovals = useCallback') + 1),
    )
    expect(historyEffect).toContain('approvalsRequestId.current += 1')
  })
})


describe('meeting participants can be re-invited after leaving or declining', () => {
  it('reactivates every non-active prior status in the atomic invite RPC', () => {
    const inviteMigration = readFileSync(
      resolve(root, 'supabase/migrations/20261117180000_meeting_invitation_evidence.sql'),
      'utf8',
    )
    expect(inviteMigration).toContain("v_existing_status NOT IN ('invited', 'joined')")
    expect(inviteMigration).toContain("SET status = 'invited'")
  })

  it('reactivates prior left, declined, no-show and removed roster entries on edit', () => {
    expect(rosterMigration).toContain("v_existing_status NOT IN ('invited', 'joined')")
    expect(rosterMigration).toContain("SET status = 'invited'")
    expect(rosterMigration).toContain("'reinvited', true")
  })
})


describe('meeting participant RPC authorization fails closed', () => {
  it('treats a missing actor role as unauthorized in the invitation RPC', () => {
    const inviteMigration = readFileSync(
      resolve(root, 'supabase/migrations/20261117180000_meeting_invitation_evidence.sql'),
      'utf8',
    )
    expect(inviteMigration).toContain("IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager')")
  })

  it('treats a missing actor role as unauthorized in the roster-sync RPC', () => {
    expect(rosterMigration).toContain("IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager')")
  })
})


describe('Meetings reads stay isolated across business workspace switches', () => {
  const meetingsSource = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')

  it('ignores a meeting list response after a newer workspace load starts', () => {
    expect(meetingsSource).toContain('const loadRequestId=useRef(0)')
    expect(meetingsSource).toContain('const requestId=++loadRequestId.current')
    expect(meetingsSource).toContain('requestId!==loadRequestId.current||!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration)')
  })

  it('does not publish staff-directory results after the workspace changes', () => {
    expect(meetingsSource).toContain('let cancelled=false;const contextGeneration=businessContextRef.current.generation;setStaffList([])')
    expect(meetingsSource).toContain('!cancelled&&!error')
    expect(meetingsSource).toContain('isBusinessContextCurrent(businessContextRef,businessId,contextGeneration)')
  })

  it('does not populate edit mode from a previous business attendee roster', () => {
    const openEdit = meetingsSource.slice(meetingsSource.indexOf('const openEdit=async'))
    const body = openEdit.slice(0, openEdit.indexOf('const create=async'))
    expect(body).toContain('m.business_id!==requestedBusinessId')
    expect(body).toContain('!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration)')
  })
})


describe('Meetings mutations are tenant-scoped and workspace-switch safe', () => {
  const meetingsSource = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')

  it('captures the business and form values before creating a meeting', () => {
    const create = meetingsSource.slice(meetingsSource.indexOf('const create=async'))
    const body = create.slice(0, create.indexOf('const update=async'))
    expect(body).toContain('const mutationBusinessId=businessId')
    expect(body).toContain('const meetingForm={...form}')
    expect(body).toContain('createMeeting(mutationBusinessId')
    expect(body).toContain('if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return')
  })

  it('scopes extended meeting writes and invitation notifications to the captured business', () => {
    const create = meetingsSource.slice(meetingsSource.indexOf('const create=async'))
    const body = create.slice(0, create.indexOf('const update=async'))
    expect(body).toContain(".eq('id',mid).eq('business_id',mutationBusinessId)")
    expect(body).toContain('business_id:mutationBusinessId')
    expect(body).toContain('if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return')
  })

  it('scopes meeting updates and attendee sync to the meeting business', () => {
    const update = meetingsSource.slice(meetingsSource.indexOf('const update=async'))
    const body = update.slice(0, update.indexOf('const remove=async'))
    expect(body).toContain('meeting.business_id!==mutationBusinessId')
    expect(body).toContain(".eq('id',meeting.id).eq('business_id',mutationBusinessId)")
    expect(body).toContain('if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return')
  })

  it('checks the affected row when deleting a meeting in the active business', () => {
    const remove = meetingsSource.slice(meetingsSource.indexOf('const remove=async'))
    const body = remove.slice(0, remove.indexOf('const remind=async'))
    expect(body).toContain(".eq('id',id).eq('business_id',mutationBusinessId).select('id').maybeSingle()")
    expect(body).toContain('if(error||!data)')
    expect(body).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration)')
  })
})


it('does not send meeting reminders from a stale business context', () => {
  const remind = meetings.slice(meetings.indexOf('const remind=async'))
  expect(remind).toContain('m.business_id!==mutationBusinessId')
  expect(remind).toContain('business_id:mutationBusinessId')
  expect(remind).toContain('if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return')
})


describe('Meetings async work rejects A-to-B-to-A stale completions', () => {
  const meetingsSource = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')

  it('increments a context generation whenever the active business changes', () => {
    expect(meetingsSource).toContain('useRef({businessId,generation:0})')
    expect(meetingsSource).toContain('businessContextRef.current.businessId!==businessId')
    expect(meetingsSource).toContain('generation:businessContextRef.current.generation+1')
  })

  it('requires both the business id and captured generation to match after awaits', () => {
    expect(meetingsSource).toContain('businessContextRef.current.businessId===id&&businessContextRef.current.generation===generation')
    expect(meetingsSource).toContain('const contextGeneration=businessContextRef.current.generation')
    expect(meetingsSource).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration)')
    expect(meetingsSource).not.toContain('activeBusinessRef.current')
  })
})


describe('meeting reminders use the persisted active participant roster', () => {
  it('loads only invited or joined participant rows before sending reminders and ignores legacy attendees JSON', () => {
    const remind = meetings.slice(meetings.indexOf('const remind=async'))
    expect(remind).toContain(".from('meeting_participants').select('staff_id')")
    expect(remind).toContain(".in('status',['invited','joined'])")
    expect(remind).not.toContain(".neq('status','removed')")
    expect(remind).toContain(".not('staff_id','is',null)")
    expect(remind).toContain('const recipientIds=[...new Set(')
    expect(remind.indexOf("from('meeting_participants')")).toBeLessThan(remind.indexOf("from('notifications').insert"))
    expect(remind).not.toContain('m.attendees')
    expect(remind).toContain("if(rosterError){showToast('Could not load the current meeting roster.")
  })
})


describe('Sarah conversation clearing stays in its originating workspace', () => {
  it('captures the business generation and ignores stale delete completions', () => {
    const clear = askAvenize.slice(
      askAvenize.indexOf('const clearConversation = async'),
      askAvenize.indexOf('\n\n  const openObject', askAvenize.indexOf('const clearConversation = async')),
    )
    expect(clear).toContain('const requestedBusinessId = activeBusinessId ?? null')
    expect(clear).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(clear).toContain('isBusinessContextCurrent(businessContextRef, requestedBusinessId, contextGeneration)')
    expect(clear.indexOf('if (!isCurrentClear()) return')).toBeGreaterThan(clear.indexOf("from('copilot_messages').delete()"))
    expect(clear.indexOf('if (!isCurrentClear()) return')).toBeLessThan(clear.indexOf('setMessages([])'))
    expect(clear).toContain(".eq('business_id', requestedBusinessId)")
  })
})


describe('meeting time ranges are validated before persistence', () => {
  const meetingsSource = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')

  it('accepts only valid clock values and requires the end to follow the start', () => {
    expect(meetingsSource).toContain('const isValidMeetingTimeRange=(start:string,end?:string)')
    expect(meetingsSource).toContain('end>start')
  })

  it('blocks invalid time ranges in both create and edit flows', () => {
    const create = meetingsSource.slice(meetingsSource.indexOf('const create=async'), meetingsSource.indexOf('const update=async'))
    const update = meetingsSource.slice(meetingsSource.indexOf('const update=async'), meetingsSource.indexOf('const remove=async'))
    expect(create).toContain('if(!isValidMeetingTimeRange(meetingForm.start_time,meetingForm.end_time))')
    expect(update).toContain('if(!isValidMeetingTimeRange(meetingForm.start_time,meetingForm.end_time))')
    expect(create.indexOf('isValidMeetingTimeRange')).toBeLessThan(create.indexOf('createMeeting('))
    expect(update.indexOf('isValidMeetingTimeRange')).toBeLessThan(update.indexOf(".from('meetings').update"))
  })
})
