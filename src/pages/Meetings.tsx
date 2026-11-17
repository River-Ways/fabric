import { formatDate } from '../lib/format'
import AvenizeState from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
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
const isBusinessContextCurrent=(context:{current:{businessId:string|null;generation:number}},id:string|null,generation:number)=>context.current.businessId===id&&context.current.generation===generation
const today=()=>{const d=new Date();const y=d.getFullYear();const m=String(d.getMonth()+1).padStart(2,'0');const day=String(d.getDate()).padStart(2,'0');return `${y}-${m}-${day}`}
const parseAgenda=(value?:string|null):AgendaItem[]=>{if(!value)return [];try{const parsed:unknown=JSON.parse(value);if(!Array.isArray(parsed))return [];return parsed.filter((item):item is AgendaItem=>Boolean(item&&typeof item==='object'&&typeof (item as AgendaItem).id==='string'&&typeof (item as AgendaItem).title==='string'&&Number.isFinite((item as AgendaItem).duration_minutes)&&typeof (item as AgendaItem).completed==='boolean'))}catch{return []}}
const time12=(v:string)=>{if(!v)return '';const [hh,mm]=v.split(':');const h=Number(hh);return `${h%12||12}:${mm} ${h>=12?'PM':'AM'}`}
const isValidMeetingTimeRange=(start:string,end?:string)=>/^(?:[01]\\d|2[0-3]):[0-5]\\d$/.test(start)&&(!end||(/^(?:[01]\\d|2[0-3]):[0-5]\\d$/.test(end)&&end>start))
const dateLabel=(v:string)=>formatDate(`${v}T00:00:00`, {weekday:'short',day:'numeric',month:'short',year:'numeric'})

export default function Meetings(){
 const {staff}=useAuth(); const {activeBusinessId}=useBusiness(); const {showToast}=useToast(); const businessId=activeBusinessId??staff?.business_id??null
 const businessContextRef=useRef({businessId,generation:0}); if(businessContextRef.current.businessId!==businessId)businessContextRef.current={businessId,generation:businessContextRef.current.generation+1}; const loadRequestId=useRef(0)
 const [meetings,setMeetings]=useState<Meeting[]>([]); const [loading,setLoading]=useState(true); const [loadError,setLoadError]=useState<string|null>(null); const [mode,setMode]=useState<Mode>('list'); const [selected,setSelected]=useState<Meeting|null>(null); const [query,setQuery]=useState(''); const [staffList,setStaffList]=useState<any[]>([]); const [invitees,setInvitees]=useState<Attendee[]>([]); const [agenda,setAgenda]=useState<AgendaItem[]>([])
 const [form,setForm]=useState({title:'',description:'',date:today(),start_time:'09:00',end_time:'10:00',location:'',notes:''})
 const load=useCallback(async()=>{const requestId=++loadRequestId.current;const requestedBusinessId=businessId;const contextGeneration=businessContextRef.current.generation;if(!requestedBusinessId){setMeetings([]);setStaffList([]);setLoading(false);setLoadError(null);return}setLoading(true);setLoadError(null);const {data,error}=await supabase.from('meetings').select('*').eq('business_id',requestedBusinessId).order('date',{ascending:true}).order('start_time',{ascending:true}).limit(100);if(requestId!==loadRequestId.current||!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration))return;if(error){console.error(error);setLoadError('Meetings could not be loaded. Check your connection and retry.');showToast('Failed to load meetings','error')}else setMeetings((data||[]).map((m:any)=>({...m,attendees:Array.isArray(m.attendees)?m.attendees:[]})));setLoading(false)},[businessId,showToast])
 useEffect(()=>{void load()},[load]); useEffect(()=>{let cancelled=false;const contextGeneration=businessContextRef.current.generation;setStaffList([]);if(businessId)supabase.from('staff').select('id,full_name,email,avatar_url').eq('business_id',businessId).then(({data,error})=>{if(!cancelled&&!error&&isBusinessContextCurrent(businessContextRef,businessId,contextGeneration))setStaffList(data||[])});return()=>{cancelled=true}},[businessId])
 const reset=()=>{setForm({title:'',description:'',date:today(),start_time:'09:00',end_time:'10:00',location:'',notes:''});setInvitees([]);setAgenda([])}
 const openCreate=()=>{reset();setMode('create')}
 const openEdit=async(m:Meeting)=>{
  const requestedBusinessId=businessId
  const contextGeneration=businessContextRef.current.generation
  if(!requestedBusinessId||m.business_id!==requestedBusinessId)return
  const {data:participantRows,error:participantError}=await supabase.from('meeting_participants').select('staff_id').eq('meeting_id',m.id).in('status',['invited','joined']).not('staff_id','is',null)
  if(!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration))return
  if(participantError){showToast('Could not load the meeting attendee roster. Try again.','error');return}
  const participantIds=(participantRows||[]).map((row:any)=>row.staff_id).filter(Boolean)
  let attendees:Attendee[]=[]
  if(participantIds.length){
   const {data:staffRows,error:staffError}=await supabase.from('staff').select('id,full_name,email').in('id',participantIds).eq('business_id',businessId)
   if(!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration))return
   if(staffError){showToast('Could not load attendee details. Try again.','error');return}
   attendees=(staffRows||[]).map((person:any)=>({id:person.id,name:person.full_name||person.email||'Team member',email:person.email||'',status:'pending' as const}))
  }
  if(!isBusinessContextCurrent(businessContextRef,requestedBusinessId,contextGeneration))return
  setSelected(m);setForm({title:m.title,description:m.description||'',date:m.date,start_time:m.start_time,end_time:m.end_time||'',location:m.location||'',notes:m.notes||''});setInvitees(attendees);setAgenda(parseAgenda(m.agenda));setMode('edit')
 }
 const create=async()=>{
  const contextGeneration=businessContextRef.current.generation
  const mutationBusinessId=businessId
  const meetingForm={...form}
  const selectedInvitees=[...invitees]
  const selectedAgenda=[...agenda]
  if(!mutationBusinessId||!staff?.id||!meetingForm.title.trim()){showToast('Meeting title is required','error');return}
  if(!isValidMeetingTimeRange(meetingForm.start_time,meetingForm.end_time)){showToast('End time must be later than the start time.','error');return}
  const scheduledStart=`${meetingForm.date}T${meetingForm.start_time}:00`;const scheduledEnd=meetingForm.end_time?`${meetingForm.date}T${meetingForm.end_time}:00`:undefined
  const created=await createMeeting(mutationBusinessId,meetingForm.title.trim(),{scheduledStart,scheduledEnd,description:meetingForm.description||undefined,createdBy:staff.id})
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(!created){showToast('Failed to schedule meeting','error');return}
  const mid=created.meeting_id
  const {data,error}=await supabase.from('meetings').update({date:meetingForm.date,start_time:meetingForm.start_time,end_time:meetingForm.end_time||null,location:meetingForm.location||null,agenda:selectedAgenda.length?JSON.stringify(selectedAgenda):null,notes:meetingForm.notes||null}).eq('id',mid).eq('business_id',mutationBusinessId).select().single()
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(error)console.error(error)
  const invitedAttendees:Attendee[]=[]
  let inviteFailures=0;let unnotified=0
  for(const a of selectedInvitees){
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   const invited=await inviteMeetingParticipant(mid,a.id)
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   if(!invited){inviteFailures++;continue}
   invitedAttendees.push(a)
   const {error:nErr}=await supabase.from('notifications').insert({business_id:mutationBusinessId,staff_id:a.id,title:'Meeting Invitation',body:`You've been invited to ${meetingForm.title.trim()} on ${dateLabel(meetingForm.date)} at ${time12(meetingForm.start_time)}`,type:'meeting',related_id:mid})
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   if(nErr)unnotified++
  }
  if(data)setMeetings(v=>[...v,{...data,attendees:invitedAttendees}])
  else await load()
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  reset();setMode('list')
  const warnings:string[]=[]
  if(error)warnings.push('some meeting details could not be saved')
  if(inviteFailures)warnings.push(`${inviteFailures} participant invitation${inviteFailures===1?'':'s'} could not be saved`)
  if(unnotified)warnings.push(`${unnotified} invitation notification${unnotified===1?'':'s'} could not be delivered`)
  showToast(warnings.length?`Meeting scheduled, but ${warnings.join('; ')}.`:'Meeting scheduled',warnings.length?'error':'success')
  logPlatformActivity('meeting.scheduled',{feature:'meetings',businessId:mutationBusinessId,result:'completed',payload:{title:meetingForm.title.trim()}})
 }
 const update=async()=>{
  const contextGeneration=businessContextRef.current.generation
  const mutationBusinessId=businessId
  const meeting=selected
  const meetingForm={...form}
  const selectedInvitees=[...invitees]
  const selectedAgenda=[...agenda]
  if(!mutationBusinessId||!meeting||meeting.business_id!==mutationBusinessId||!meetingForm.title.trim())return
  if(!isValidMeetingTimeRange(meetingForm.start_time,meetingForm.end_time)){showToast('End time must be later than the start time.','error');return}
  const {data,error}=await supabase.from('meetings').update({title:meetingForm.title.trim(),description:meetingForm.description||null,date:meetingForm.date,start_time:meetingForm.start_time,end_time:meetingForm.end_time||null,location:meetingForm.location||null,agenda:selectedAgenda.length?JSON.stringify(selectedAgenda):null,notes:meetingForm.notes||null,updated_at:new Date().toISOString()}).eq('id',meeting.id).eq('business_id',mutationBusinessId).select().single()
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(error){showToast('Failed to update meeting','error');return}
  const {data:syncData,error:syncError}=await supabase.rpc('sync_meeting_participants',{p_meeting_id:meeting.id,p_staff_ids:selectedInvitees.map(a=>a.id)})
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(syncError){
   console.error('[meetings] attendee roster sync failed:',syncError)
   await load()
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   setSelected({...data,attendees:meeting.attendees||[]})
   setMode('detail')
   showToast('Meeting details saved, but attendee changes could not be saved. Reopen the meeting and retry.','error')
   return
  }
  const addedIds=Array.isArray(syncData?.added_staff_ids)?syncData.added_staff_ids as string[]:[]
  let notificationFailures=0
  for(const attendee of selectedInvitees.filter(a=>addedIds.includes(a.id))){
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   const {error:notificationError}=await supabase.from('notifications').insert({business_id:mutationBusinessId,staff_id:attendee.id,title:'Meeting Invitation',body:"You've been invited to "+meetingForm.title.trim()+" on "+dateLabel(meetingForm.date)+" at "+time12(meetingForm.start_time),type:'meeting',related_id:meeting.id})
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   if(notificationError)notificationFailures++
  }
  const updatedMeeting={...data,attendees:selectedInvitees}
  setMeetings(v=>v.map(m=>m.id===meeting.id?updatedMeeting:m))
  setSelected(updatedMeeting);setMode('detail')
  showToast(notificationFailures?'Meeting updated; '+notificationFailures+' invitation notification(s) could not be delivered.':'Meeting and attendee roster updated',notificationFailures?'error':'success')
 }
 const remove=async(id:string)=>{
  const contextGeneration=businessContextRef.current.generation
  const mutationBusinessId=businessId
  const meeting=meetings.find(item=>item.id===id)
  if(!mutationBusinessId||!meeting||meeting.business_id!==mutationBusinessId||!confirm('Delete this meeting?'))return
  const {data,error}=await supabase.from('meetings').delete().eq('id',id).eq('business_id',mutationBusinessId).select('id').maybeSingle()
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(error||!data){showToast('Failed to delete meeting','error');return}
  setMeetings(v=>v.filter(m=>m.id!==id));setSelected(null);setMode('list');showToast('Meeting deleted','success')
 }
 const remind=async(m:Meeting)=>{
  const contextGeneration=businessContextRef.current.generation
  const mutationBusinessId=businessId
  if(!mutationBusinessId||m.business_id!==mutationBusinessId)return
  const {data:participantRows,error:rosterError}=await supabase.from('meeting_participants').select('staff_id').eq('meeting_id',m.id).in('status',['invited','joined']).not('staff_id','is',null)
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(rosterError){showToast('Could not load the current meeting roster. Try again.','error');return}
  const recipientIds=[...new Set((participantRows||[]).map((row:any)=>row.staff_id).filter((id:any):id is string=>typeof id==='string'&&id.length>0))]
  if(!recipientIds.length){showToast('No active participants to remind','error');return}
  let sent=0
  for(const staffId of recipientIds){
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   const {error}=await supabase.from('notifications').insert({business_id:mutationBusinessId,staff_id:staffId,title:'Meeting Reminder',body:m.title+' starts at '+time12(m.start_time),type:'reminder',related_id:m.id})
   if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
   if(!error)sent++
  }
  if(!isBusinessContextCurrent(businessContextRef,mutationBusinessId,contextGeneration))return
  if(sent===0){showToast('Reminders could not be sent — please try again','error');return}
  showToast(sent===recipientIds.length?'Reminders sent to '+sent+' participant'+(sent===1?'':'s'):'Sent '+sent+' of '+recipientIds.length+' reminders',sent===recipientIds.length?'success':'error')
 }
 if(loading)return <AvenizeState kind="loading" title="Preparing meetings" description="Loading your schedule and participants." />
 if(loadError)return <AvenizeState kind="error" title="Meetings are unavailable" description={loadError} action={{label:"Retry",onClick:()=>void load()}} />
 const filtered=meetings.filter(m=>m.title.toLowerCase().includes(query.toLowerCase()))
 if(mode==='create'||mode==='edit')return <div className="max-w-4xl mx-auto pb-20"><button onClick={()=>setMode('list')} className="av-direct-manipulation mb-6 text-sm text-[var(--av-text)]/60">← Back to meetings</button><AvenizeVisualCard kind="workspace" className="p-6 space-y-6"><div><h1 className="text-2xl font-bold text-[var(--av-text)]">{mode==='create'?'Schedule meeting':'Edit meeting'}</h1><p className="text-sm text-[var(--av-text)]/55 mt-1">Meet inside Avenize. No Zoom, Teams or external meeting link is required.</p></div><input className="w-full rounded-xl border border-black/10 p-3" placeholder="Meeting title" value={form.title} onChange={e=>setForm({...form,title:e.target.value})}/><textarea className="w-full rounded-xl border border-black/10 p-3" placeholder="Description" rows={3} value={form.description} onChange={e=>setForm({...form,description:e.target.value})}/><div className="grid md:grid-cols-3 gap-3"><input type="date" className="rounded-xl border border-black/10 p-3" value={form.date} onChange={e=>setForm({...form,date:e.target.value})}/><input type="time" className="rounded-xl border border-black/10 p-3" value={form.start_time} onChange={e=>setForm({...form,start_time:e.target.value})}/><input type="time" className="rounded-xl border border-black/10 p-3" value={form.end_time} onChange={e=>setForm({...form,end_time:e.target.value})}/></div><input className="w-full rounded-xl border border-black/10 p-3" placeholder="Physical location (optional)" value={form.location} onChange={e=>setForm({...form,location:e.target.value})}/><AttendeeSelector allStaff={staffList} selectedAttendees={invitees} onAttendeesChange={setInvitees}/><AgendaBuilder items={agenda} onChange={setAgenda}/><textarea className="w-full rounded-xl border border-black/10 p-3" placeholder="Preparation notes" rows={3} value={form.notes} onChange={e=>setForm({...form,notes:e.target.value})}/><button onClick={mode==='create'?create:update} className="av-direct-manipulation w-full rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] py-3 font-semibold">{mode==='create'?'Schedule Avenize Meeting':'Save changes'}</button></AvenizeVisualCard></div>
 if(mode==='detail'&&selected)return <div className="max-w-5xl mx-auto pb-20"><button onClick={()=>setMode('list')} className="av-direct-manipulation mb-6 text-sm text-[var(--av-text)]/60">← Back to meetings</button><AvenizeVisualCard kind="workspace" className="p-6"><div className="flex flex-col md:flex-row md:items-start md:justify-between gap-4"><div><span className="text-xs uppercase tracking-wide text-[var(--av-primary)]">Avenize Meeting</span><h1 className="text-3xl font-bold text-[var(--av-text)] mt-1">{selected.title}</h1><p className="text-[var(--av-text)]/55 mt-2">{dateLabel(selected.date)} · {time12(selected.start_time)}{selected.end_time?` – ${time12(selected.end_time)}`:''}</p></div><div className="flex gap-2">{selected.status==='completed'?<a href={`/app/meetings/${selected.id}/report`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold"><FileText size={18}/> View record</a>:<a href={`/app/meeting-capture?meeting=${selected.id}`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold"><Video size={18}/> Join in Avenize</a>}<button onClick={()=>openEdit(selected)} className="av-direct-manipulation rounded-xl border border-black/10 px-4">Edit</button></div></div>{selected.description&&<p className="mt-6 text-[var(--av-text)]/70">{selected.description}</p>}<div className="mt-8 grid md:grid-cols-3 gap-4"><div className="rounded-xl bg-[#F8F9FA] p-4"><Calendar size={18}/><p className="font-medium mt-2">{dateLabel(selected.date)}</p></div><div className="rounded-xl bg-[#F8F9FA] p-4"><Clock size={18}/><p className="font-medium mt-2">{time12(selected.start_time)}</p></div><div className="rounded-xl bg-[#F8F9FA] p-4"><Users size={18}/><p className="font-medium mt-2">{selected.attendees?.length||0} participants</p></div></div><div className="mt-8"><h2 className="font-semibold mb-3">Agenda</h2>{selected.agenda?<pre className="whitespace-pre-wrap text-sm text-[var(--av-text)]/65 bg-[#F8F9FA] rounded-xl p-4">{selected.agenda}</pre>:<p className="text-sm text-[var(--av-text)]/45">No agenda added.</p>}</div><div className="mt-8 flex flex-wrap gap-2">{(selected as unknown as {related_entity_type?:string}).related_entity_type&&['deal','lead'].includes((selected as unknown as {related_entity_type?:string}).related_entity_type||'')&&<a href={`/app/quotes`} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-success)] text-[var(--av-on-primary)] px-4 py-2"><FileText size={16}/> Create quote</a>}<button onClick={()=>remind(selected)} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl border border-black/10 px-4 py-2"><Bell size={16}/> Remind participants</button><button onClick={()=>remove(selected.id)} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl border border-red-200 text-red-600 px-4 py-2"><Trash2 size={16}/> Delete</button></div></AvenizeVisualCard></div>
 return <div className="pb-20" data-avenize-surface="meetings" data-avenize-perspective="see-understand-decide-act-learn-improve"><AvenizePageHeader title="Meetings" description="Host, join and capture meetings directly inside Avenize."><button onClick={openCreate} className="av-direct-manipulation inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] px-5 py-3 font-semibold"><AvenizeIcon name="add" size={18}/> New meeting</button></AvenizePageHeader><div className="relative mb-6"><Search size={18} className="av-direct-manipulation absolute left-4 top-1/2 -translate-y-1/2 text-[var(--av-text)]/35"/><input className="w-full rounded-xl border border-black/10 pl-11 pr-4 py-3" placeholder="Search meetings" value={query} onChange={e=>setQuery(e.target.value)}/></div>{filtered.length===0?<AvenizeState kind={query ? "no-results" : "first-use"} title={query ? "No matching meetings" : "No meetings yet"} description={query ? "Try another meeting title or clear your search." : "Schedule your first Avenize meeting to bring decisions and follow-through into the workspace."} action={{label:query ? "Clear search" : "Schedule meeting",onClick:()=>query ? setQuery("") : openCreate()}}/>:<div className="space-y-3">{filtered.map(m=><button key={m.id} onClick={()=>{setSelected(m);setMode('detail')}} className="av-direct-manipulation w-full text-left av-visual-card av-visual-card--workspace rounded-2xl border border-black/5 p-5 hover:border-[var(--av-primary)]/30 transition"><div className="flex items-center justify-between gap-4"><div><div className="flex items-center gap-2 mb-2"><span className={`text-xs px-2 py-1 rounded-full ${m.status==='completed'?'bg-green-50 text-green-700':m.status==='in_progress'?'bg-blue-50 text-blue-700':'bg-black/[0.04] text-[var(--av-text)]/60'}`}>{m.status.replace('_',' ')}</span><span className="text-xs text-[var(--av-text)]/45">{dateLabel(m.date)}</span></div><h3 className="font-semibold text-[var(--av-text)]">{m.title}</h3><p className="text-sm text-[var(--av-text)]/55 mt-1">{time12(m.start_time)}{m.end_time?` – ${time12(m.end_time)}`:''} · {m.attendees?.length||0} participants</p></div><ExternalLink size={18} className="av-direct-manipulation text-[var(--av-text)]/30"/></div></button>)}</div>}</div>
}
