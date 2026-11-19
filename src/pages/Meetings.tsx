import { formatDate } from '../lib/format'
import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { logPlatformActivity } from '../lib/riverwaysActivity'
import { createMeeting, inviteMeetingParticipant } from '../lib/businessOS'
import { AttendeeSelector, AgendaBuilder } from '../components/MeetingComponents'
import { Calendar, Clock, Plus, Search, Video, Users, Bell, Trash2, ExternalLink, FileText } from 'lucide-react'
import { AvenizeIcon } from '../components/ui/avenize-icon'
import { AvenizeVisualCard } from '../components/ui/avenize-visual-cards'

interface Attendee { id:string; name:string; email:string; status:'pending'|'accepted'|'declined'|'tentative' }
interface Meeting { id:string; title:string; description?:string; date:string; start_time:string; end_time?:string; location?:string; meeting_link?:string; attendees:Attendee[]; agenda?:string; notes?:string; status:'scheduled'|'in_progress'|'completed'|'cancelled'; staff_id:string; business_id:string }
interface AgendaItem { id:string; title:string; duration_minutes:number; completed:boolean }
type Mode='list'|'create'|'detail'|'edit'
const today=()=>{const d=new Date();return [d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-')}
const time12=(v:string)=>{if(!v)return '';const [hh,mm]=v.split(':');const h=Number(hh);return `${h%12||12}:${mm} ${h>=12?'PM':'AM'}`}
const dateLabel=(v:string)=>formatDate(`${v}T00:00:00`, {weekday:'short',day:'numeric',month:'short',year:'numeric'})

export default function Meetings(){
 const {staff}=useAuth(); const {activeBusinessId,loading:businessLoading}=useBusiness(); const {showToast}=useToast(); const businessId=businessLoading?null:(activeBusinessId??staff?.business_id??null)
 const loadGenerationRef=useRef(0); const businessIdRef=useRef<string|null>(businessId); businessIdRef.current=businessId
 const [activeStaffId,setActiveStaffId]=useState<string|null>(null)
 const [meetings,setMeetings]=useState<Meeting[]>([]); const [loading,setLoading]=useState(true); const [loadError,setLoadError]=useState<string|null>(null); const [mode,setMode]=useState<Mode>('list'); const [selected,setSelected]=useState<Meeting|null>(null); const [query,setQuery]=useState(''); const [staffList,setStaffList]=useState<any[]>([]); const [invitees,setInvitees]=useState<Attendee[]>([]); const [agenda,setAgenda]=useState<AgendaItem[]>([])
 const [form,setForm]=useState({title:'',description:'',date:today(),start_time:'09:00',end_time:'10:00',location:'',notes:''})
 const load=useCallback(async()=>{
  const generation=++loadGenerationRef.current
  if(businessLoading){setLoading(true);return}
  if(!businessId||!staff?.user_id){setMeetings([]);setStaffList([]);setActiveStaffId(null);setSelected(null);setMode('list');setLoading(false);return}
  setLoading(true);setLoadError(null);setMeetings([]);setStaffList([]);setActiveStaffId(null);setSelected(null);setMode('list')
  const [{data,error},{data:members,error:membersError},{data:activeMember,error:activeMemberError}]=await Promise.all([
   supabase.from('meetings').select('*').eq('business_id',businessId).order('date',{ascending:true}).order('start_time',{ascending:true}).limit(100),
   supabase.from('staff').select('id,full_name,email,avatar_url').eq('business_id',businessId).or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true'),
   supabase.from('staff').select('id').eq('business_id',businessId).eq('user_id',staff.user_id).or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true').maybeSingle()
  ])
  if(generation!==loadGenerationRef.current||businessIdRef.current!==businessId)return
  if(error||membersError){console.error(error||membersError);setLoadError('Meetings or staff could not be loaded. Check your connection and retry.');showToast('Failed to load meetings and participants','error');setLoading(false);return}
  const meetingRows=data||[]
  const meetingIds=meetingRows.map((m:any)=>m.id)
  let participantRows:any[]=[]
  if(meetingIds.length){
   const {data:rows,error:participantError}=await supabase.from('meeting_participants').select('meeting_id,staff_id,status,staff:staff(id,full_name,email)').in('meeting_id',meetingIds)
   if(participantError){console.error(participantError);setLoadError('Meeting participants could not be loaded. Retry to see accurate attendance.');showToast('Failed to load meeting participants','error');setLoading(false);return}
   participantRows=rows||[]
  }
  if(generation!==loadGenerationRef.current||businessIdRef.current!==businessId)return
  const mapped=meetingRows.map((m:any)=>{
   const meetingParticipants=participantRows.filter((p:any)=>p.meeting_id===m.id)
   const relational=meetingParticipants.filter((p:any)=>p.status!=='removed'&&p.staff_id)
   const attendees=meetingParticipants.length?relational.map((p:any)=>({
    id:p.staff_id,
    name:p.staff?.full_name||'Team member',
    email:p.staff?.email||'',
    status:p.status==='declined'?'declined':p.status==='invited'?'pending':'accepted'
   })):Array.isArray(m.attendees)?m.attendees:[]
   return {...m,attendees}
  })
  setMeetings(mapped)
  if(!activeMemberError)setActiveStaffId(activeMember?.id??null)
  setStaffList(members||[]);setLoading(false)
 },[businessId,businessLoading,staff?.user_id,showToast])
 useEffect(()=>{void load()},[load])
 const reset=()=>{setForm({title:'',description:'',date:today(),start_time:'09:00',end_time:'10:00',location:'',notes:''});setInvitees([]);setAgenda([])}
 const openCreate=()=>{reset();setMode('create')}; const openEdit=(m:Meeting)=>{setSelected(m);setForm({title:m.title,description:m.description||'',date:m.date,start_time:m.start_time,end_time:m.end_time||'',location:m.location||'',notes:m.notes||''});setInvitees(m.attendees||[]);setAgenda(m.agenda?JSON.parse(m.agenda):[]);setMode('edit')}
 const create=async()=>{if(!businessId||!activeStaffId){showToast('A staff profile in this business is required to host a meeting. You can still view and manage existing meetings.','error');return}if(!form.title.trim()){showToast('Meeting title is required','error');return}
  if(!form.date||(form.end_time&&form.end_time<=form.start_time)){showToast('Choose a valid date and an end time after the start time.','error');return}
  const scheduledStart=new Date(`${form.date}T${form.start_time}:00`).toISOString();const scheduledEnd=form.end_time?new Date(`${form.date}T${form.end_time}:00`).toISOString():undefined
  const created=await createMeeting(businessId,form.title.trim(),{scheduledStart,scheduledEnd,description:form.description||undefined,createdBy:activeStaffId})
  if(!created){showToast('Failed to schedule meeting','error');return}
  const mid=created.meeting_id
  // A workspace switch can happen while the create RPC is in flight. Never
  // let the old request update or repopulate the newly selected workspace.
  if(businessIdRef.current!==businessId)return
  // Persist extended fields only inside the business that created the meeting.
  const {data,error}=await supabase.from('meetings').update({date:form.date,start_time:form.start_time,end_time:form.end_time||null,location:form.location||null,agenda:agenda.length?JSON.stringify(agenda):null,notes:form.notes||null}).eq('id',mid).eq('business_id',businessId).select().single()
  if(businessIdRef.current!==businessId)return
  if(error){console.error(error);showToast('Meeting created but details failed to save','error')}
  // Invite attendees as relational participants (evidence model) + notify.
  let unnotified=0;for(const a of invitees){const invited=await inviteMeetingParticipant(mid,a.id);if(!invited){unnotified++;continue}const {error:nErr}=await supabase.from('notifications').insert({business_id:businessId,staff_id:a.id,title:'Meeting Invitation',body:`You've been invited to ${form.title.trim()} on ${dateLabel(form.date)} at ${time12(form.start_time)}`,type:'meeting',related_id:mid});if(nErr)unnotified++}
  if(data)setMeetings(v=>[...v,{...data,attendees:invitees}])
  reset();setMode('list');showToast(unnotified?`Meeting scheduled, but ${unnotified} invitee${unnotified===1?'':'s'} could not be notified`:'Meeting scheduled',unnotified?'error':'success');logPlatformActivity('meeting.scheduled',{feature:'meetings',businessId,result:'completed',payload:{title:form.title.trim()}})}
 const update=async()=>{
  if(!businessId||!selected||!form.title.trim())return
  if(!form.date||(form.end_time&&form.end_time<=form.start_time)){showToast('Choose a valid date and an end time after the start time.','error');return}
  const scheduledStart=new Date(`${form.date}T${form.start_time}:00`).toISOString()
  const scheduledEnd=form.end_time?new Date(`${form.date}T${form.end_time}:00`).toISOString():null
  const {data,error}=await supabase.from('meetings').update({title:form.title.trim(),description:form.description||null,date:form.date,start_time:form.start_time,end_time:form.end_time||null,scheduled_start:scheduledStart,scheduled_end:scheduledEnd,location:form.location||null,agenda:agenda.length?JSON.stringify(agenda):null,notes:form.notes||null,updated_at:new Date().toISOString()}).eq('id',selected.id).eq('business_id',businessId).select().single()
  if(error){showToast('Failed to update meeting','error');return}
  const {data:existing,error:participantReadError}=await supabase.from('meeting_participants').select('id,staff_id,status').eq('meeting_id',selected.id)
  if(participantReadError){showToast('Meeting details saved, but participants could not be synchronized. Retry editing participants.','error');return}
  const existingByStaff=new Map((existing||[]).filter((row:any)=>row.staff_id).map((row:any)=>[row.staff_id,row]))
  const selectedIds=new Set(invitees.map(person=>person.id))
  let participantFailures=0
  for(const person of invitees){
   const current:any=existingByStaff.get(person.id)
   if(!current||['removed','declined','no_show'].includes(current.status)){
    const ok=await inviteMeetingParticipant(selected.id,person.id)
    if(!ok){participantFailures++;continue}
    const {error:notifyError}=await supabase.from('notifications').insert({business_id:businessId,staff_id:person.id,title:'Meeting Invitation',body:`You've been invited to ${form.title.trim()} on ${dateLabel(form.date)} at ${time12(form.start_time)}`,type:'meeting',related_id:selected.id})
    if(notifyError)participantFailures++
   }
  }
  for(const row of existing||[]){
   if(row.staff_id&&!selectedIds.has(row.staff_id)&&row.status!=='removed'){
    const {error:removeError}=await supabase.from('meeting_participants').update({status:'removed',left_at:new Date().toISOString(),updated_at:new Date().toISOString()}).eq('id',row.id).eq('meeting_id',selected.id)
    if(removeError)participantFailures++
   }
  }
  const updated={...data,attendees:invitees}
  setMeetings(v=>v.map(m=>m.id===selected.id?updated:m));setSelected(updated);setMode('detail')
  showToast(participantFailures?'Meeting saved, but some participant changes or notifications failed.':'Meeting and participants updated',participantFailures?'error':'success')
 }
 const remove=async(id:string)=>{if(!businessId)return;if(!confirm('Delete this meeting?'))return;const {error}=await supabase.from('meetings').delete().eq('id',id).eq('business_id',businessId);if(error){showToast('Failed to delete meeting','error');return}setMeetings(v=>v.filter(m=>m.id!==id));setSelected(null);setMode('list');showToast('Meeting deleted','success')}
 const remind=async(m:Meeting)=>{const recipients=m.attendees||[];if(!recipients.length){showToast('No participants to remind','error');return}let sent=0;for(const a of recipients){const {error}=await supabase.from('notifications').insert({business_id:businessId,staff_id:a.id,title:'Meeting Reminder',body:`${m.title} starts at ${time12(m.start_time)}`,type:'reminder',related_id:m.id});if(!error)sent++}if(sent===0){showToast('Reminders could not be sent — please try again','error');return}showToast(sent===recipients.length?`Reminders sent to ${sent} participant${sent===1?'':'s'}`:`Sent ${sent} of ${recipients.length} reminders`,sent===recipients.length?'success':'error')}
 if(loading)return <div className="av-loading-structure min-h-48 rounded-2xl p-6" aria-busy="true" aria-label="Loading meetings"><div className="h-5 w-40 rounded bg-[var(--av-surface-3)]"/><div className="mt-4 h-24 rounded-xl bg-[var(--av-surface-2)]"/></div>
 if(loadError)return <div className="av-state-error rounded-2xl p-6" role="alert"><h2 className="font-semibold">Meetings need attention</h2><p className="mt-1 text-sm">{loadError}</p><button type="button" onClick={()=>void load()} className="av-direct-manipulation mt-4 rounded-xl border px-4 py-2 text-sm font-medium">Retry</button></div>
 const filtered=meetings.filter(m=>m.title.toLowerCase().includes(query.toLowerCase()))
 if(mode==='create'||mode==='edit')return <div className="max-w-4xl mx-auto pb-20"><button onClick={()=>setMode('list')} className="av-direct-manipulation mb-6 text-sm text-[var(--av-text)]/60">← Back to meetings</button><AvenizeVisualCard kind="workspace" className="p-6 space-y-6"><div><h1 className="text-2xl font-bold text-[var(--av-text)]">{mode==='create'?'Schedule meeting':'Edit meeting'}</h1><p className="text-sm text-[var(--av-text)]/55 mt-1">Meet inside Avenize. No Zoom, Teams or external meeting link is required.</p></div><input className="w-full rounded-xl border border-black/10 p-3" placeholder="Meeting title" value={form.title} onChange={e=>setForm({...form,title:e.target.value})}/><textarea className="w-full rounded-xl border border-black/10 p-3" placeholder="Description" rows={3} value={form.description} onChange={e=>setForm({...form,description:e.target.value})}/><div className="grid md:grid-cols-3 gap-3"><input type="date" className="rounded-xl border border-black/10 p-3" value={form.date} onChange={e=>setForm({...form,date:e.target.value})}/><input type="time" className="rounded-xl border border-black/10 p-3" value={form.start_time} onChange={e=>setForm({...form,start_time:e.target.value})}/><input type="time" className="rounded-xl border border-black/10 p-3" value={form.end_time} onChange={e=>setForm({...form,end_time:e.target.value})}/></div><input className="w-full rounded-xl border border-black/10 p-3" placeholder="Physical location (optional)" value={form.location} onChange={e=>setForm({...form,location:e.target.value})}/><AttendeeSelector allStaff={staffList} selectedAttendees={invitees} onAttendeesChange={setInvitees}/><AgendaBuilder items={agenda} onChange={setAgenda}/><textarea className="w-full rounded-xl border border-black/10 p-3" placeholder="Preparation notes" rows={3} value={form.notes} onChange={e=>setForm({...form,notes:e.target.value})}/><button onClick={mode==='create'?create:update} className="av-direct-manipulation w-full rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] py-3 font-semibold">{mode==='create'?'Schedule Avenize Meeting':'Save changes'}</button></AvenizeVisualCard></div>
 if(mode==='detail'&&selected)return <div className="max-w-5xl mx-auto pb-20"><button onClick={()=>setMode('list')} className="av-direct-manipulation mb-6 text-sm text-[var(--av-text)]/60">← Back to meetings</button><AvenizeVisualCard kind="workspace" className="p-6"><div className="flex flex-col md:flex-row md:items-start md:justify-between gap-4"><div><span className="text-xs uppercase tracking-wide text-[var(--av-primary)]">Avenize Meeting</span><h1 className="text-3xl font-bold text-[var(--av-text)] mt-1">{selected.title}</h1><p className="text-[var(--av-text)]/55 mt-2">{dateLabel(selected.date)} · {time12(selected.start_time)}{selected.end_time?` – ${time12(selected.end_time)}`:''}</p></div><div className="flex gap-2">{selected.status==='completed'?<a href={`/app/meetings/${selected.id}/report`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold"><FileText size={18}/> View record</a>:<a href={`/app/meeting-capture?meeting=${selected.id}`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold"><Video size={18}/> Join in Avenize</a>}<button onClick={()=>openEdit(selected)} className="av-direct-manipulation rounded-xl border border-black/10 px-4">Edit</button></div></div>{selected.description&&<p className="mt-6 text-[var(--av-text)]/70">{selected.description}</p>}<div className="mt-8 grid md:grid-cols-3 gap-4"><div className="rounded-xl bg-[#F8F9FA] p-4"><Calendar size={18}/><p className="font-medium mt-2">{dateLabel(selected.date)}</p></div><div className="rounded-xl bg-[#F8F9FA] p-4"><Clock size={18}/><p className="font-medium mt-2">{time12(selected.start_time)}</p></div><div className="rounded-xl bg-[#F8F9FA] p-4"><Users size={18}/><p className="font-medium mt-2">{selected.attendees?.length||0} participants</p></div></div><div className="mt-8"><h2 className="font-semibold mb-3">Participants</h2>{selected.attendees?.length?<div className="grid sm:grid-cols-2 gap-2">{selected.attendees.map((person)=><div key={person.id} className="flex items-center justify-between gap-3 rounded-xl border border-black/5 p-3"><div className="min-w-0"><p className="font-medium text-sm truncate">{person.name||'Team member'}</p><p className="text-xs text-[var(--av-text)]/50 truncate">{person.email||'No email on file'}</p></div><span className="text-xs rounded-full bg-black/[0.04] px-2 py-1 capitalize">{person.status}</span></div>)}</div>:<p className="text-sm text-[var(--av-text)]/45">No participants invited yet.</p>}</div><div className="mt-8"><h2 className="font-semibold mb-3">Agenda</h2>{selected.agenda?<pre className="whitespace-pre-wrap text-sm text-[var(--av-text)]/65 bg-[#F8F9FA] rounded-xl p-4">{selected.agenda}</pre>:<p className="text-sm text-[var(--av-text)]/45">No agenda added.</p>}</div><div className="mt-8 flex flex-wrap gap-2">{(selected as unknown as {related_entity_type?:string}).related_entity_type&&['deal','lead'].includes((selected as unknown as {related_entity_type?:string}).related_entity_type||'')&&<a href={`/app/quotes`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-success)] text-[var(--av-on-primary)] px-4 py-2"><FileText size={16}/> Create quote</a>}<button onClick={()=>remind(selected)} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl border border-black/10 px-4 py-2"><Bell size={16}/> Remind participants</button><button onClick={()=>remove(selected.id)} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl border border-red-200 text-red-600 px-4 py-2"><Trash2 size={16}/> Delete</button></div></AvenizeVisualCard></div>
 return <div className="pb-20" data-avenize-surface="meetings" data-avenize-perspective="see-understand-decide-act-learn-improve"><div className="flex flex-col md:flex-row md:items-center md:justify-between gap-4 mb-6"><div><h1 className="text-2xl font-bold text-[var(--av-text)]">Meetings</h1><p className="text-sm text-[var(--av-text)]/55 mt-1">Host, join and capture meetings directly inside Avenize.</p>{!loading&&!activeStaffId&&<p className="text-xs text-[var(--av-text)]/55 mt-2">A staff profile in this business is required to host a new meeting. You can still view and manage existing meetings.</p>}</div><button onClick={openCreate} disabled={!activeStaffId} title={!activeStaffId ? "A staff profile in this business is required to host a meeting." : undefined} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold disabled:opacity-40 disabled:cursor-not-allowed"><AvenizeIcon name="add" size={18}/> New meeting</button></div><div className="relative mb-6"><Search size={18} className="av-direct-manipulation absolute left-4 top-1/2 -translate-y-1/2 text-[var(--av-text)]/35"/><input className="w-full rounded-xl border border-black/10 pl-11 pr-4 py-3" placeholder="Search meetings" value={query} onChange={e=>setQuery(e.target.value)}/></div>{loading?<div className="py-16 flex justify-center"><AvenizeIcon name="loading" size={24} className="av-direct-manipulation animate-spin text-[var(--av-primary)]"/></div>:filtered.length===0?<AvenizeVisualCard kind="story" className="border-dashed py-16 text-center"><Video size={40} className="av-direct-manipulation mx-auto text-[var(--av-text)]/25 mb-3"/><p className="font-medium">No meetings yet</p><button onClick={openCreate} disabled={!activeStaffId} title={!activeStaffId ? "A staff profile in this business is required to host a meeting." : undefined} className="av-direct-manipulation mt-4 text-[var(--av-primary)] font-medium">Schedule your first Avenize meeting</button></AvenizeVisualCard>:<div className="space-y-3">{filtered.map(m=><button key={m.id} onClick={()=>{setSelected(m);setMode('detail')}} className="av-direct-manipulation w-full text-left av-visual-card av-visual-card--workspace rounded-2xl border border-black/5 p-5 hover:border-[var(--av-primary)]/30 transition"><div className="flex items-center justify-between gap-4"><div><div className="flex items-center gap-2 mb-2"><span className={`text-xs px-2 py-1 rounded-full ${m.status==='completed'?'bg-green-50 text-green-700':m.status==='in_progress'?'bg-blue-50 text-blue-700':'bg-black/[0.04] text-[var(--av-text)]/60'}`}>{m.status.replace('_',' ')}</span><span className="text-xs text-[var(--av-text)]/45">{dateLabel(m.date)}</span></div><h3 className="font-semibold text-[var(--av-text)]">{m.title}</h3><p className="text-sm text-[var(--av-text)]/55 mt-1">{time12(m.start_time)}{m.end_time?` – ${time12(m.end_time)}`:''} · {m.attendees?.length||0} participants</p></div><ExternalLink size={18} className="av-direct-manipulation text-[var(--av-text)]/30"/></div></button>)}</div>}</div>
}
