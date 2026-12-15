import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { resolveActiveStaffMembership } from '../_shared/active-business.ts'

const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}})

// Every failure transition is a compare-and-set against the exact tenant and
// the processing state claimed by this invocation. This prevents a stale
// request from overwriting a newer retry or a completed transcript.
const markTranscriptFailed=async(admin:any,meetingId:string,businessId:string)=>{
  const {data,error}=await admin.from('meetings')
    .update({transcript_status:'failed'})
    .eq('id',meetingId)
    .eq('business_id',businessId)
    .eq('transcript_status','processing')
    .select('id')
    .maybeSingle()
  if(error||!data){
    console.error('meeting transcription failure transition was not applied',{meetingId,businessId,error})
    return false
  }
  return true
}

Deno.serve(async (req)=>{
  if(req.method==='OPTIONS') return new Response(null,{status:204,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}})
  if(req.method!=='POST') return json({error:'POST only'},405)

  const url=Deno.env.get('SUPABASE_URL')
  const serviceKey=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const anonKey=Deno.env.get('SUPABASE_ANON_KEY')
  const openaiKey=Deno.env.get('OPENAI_API_KEY')
  if(!url||!serviceKey||!anonKey||!openaiKey) return json({error:'Meeting transcription is not configured'},503)

  const token=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!token) return json({error:'Unauthorized'},401)
  const admin=createClient(url,serviceKey)
  const {data:{user},error:authError}=await admin.auth.getUser(token)
  if(authError||!user) return json({error:'Unauthorized'},401)

  const parsedBody=await parseStrictJsonObject(req)
  if(!parsedBody.ok) return json({error:parsedBody.error},parsedBody.status)
  const body=parsedBody.value
  if(rejectUnknownFields(body,['meeting_id','storage_path','duration_seconds','business_id']).length) return json({error:'Unknown request fields'},400)
  if(typeof body.meeting_id!=='string'||!/^([0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})$/i.test(body.meeting_id)) return json({error:'meeting_id is invalid'},400)
  if(typeof body.storage_path!=='string'||!body.storage_path.trim()||body.storage_path.length>512||body.storage_path.includes('..')||body.storage_path.includes('\\')) return json({error:'storage_path is invalid'},400)
  const meetingId=body.meeting_id
  const storagePath=body.storage_path.trim()
  if(!storagePath.startsWith(`meetings/${meetingId}/`)) return json({error:'Recording not found'},404)
  const durationInput=body.duration_seconds===undefined?0:Number(body.duration_seconds)
  if(!Number.isFinite(durationInput)||durationInput<0||durationInput>86400) return json({error:'duration_seconds is invalid'},400)
  const durationSeconds=Math.round(durationInput)

  const userClient=createClient(url,anonKey,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false,autoRefreshToken:false}})
  const resolution=await resolveActiveStaffMembership(userClient,user.id,body.business_id)
  if(!resolution.membership) return json({error:resolution.error},resolution.status)
  const staff=resolution.membership
  if(!staff.id) return json({error:'Meeting transcription requires a direct active staff membership in the selected business.'},403)

  const {data:meeting}=await admin.from('meetings').select('id,business_id,created_by,visibility').eq('id',meetingId).eq('business_id',staff.business_id).maybeSingle()
  if(!meeting) return json({error:'Meeting not found'},404)

  // Private recordings are organizer-only. For other visibility modes, require
  // the organizer or an explicitly listed staff participant; tenant membership
  // alone never grants access to a recording.
  if (meeting.visibility === 'private' && meeting.created_by !== staff.id) {
    return json({error:'Not authorized for this meeting'},403)
  }
  if (meeting.created_by !== staff.id) {
    const {data:participation,error:participationError}=await admin.from('meeting_participants').select('id').eq('meeting_id',meetingId).eq('staff_id',staff.id).in('status',['invited','joined','left']).maybeSingle()
    if (participationError || !participation) return json({error:'Not authorized for this meeting'},403)
  }

  // Never let a caller use the service role to download an arbitrary object.
  // The requested path must already be registered as media for this exact meeting.
  const {data:media,error:mediaError}=await admin.from('meeting_media').select('id').eq('meeting_id',meetingId).eq('storage_path',storagePath).maybeSingle()
  if(mediaError||!media) return json({error:'Recording not found'},404)

  // Claim transcription atomically so repeated requests or concurrent clients
  // cannot create duplicate paid provider jobs for the same meeting.
  const {data:claimed,error:claimError}=await admin.from('meetings')
    .update({transcript_status:'processing'})
    .eq('id',meetingId)
    .eq('business_id',staff.business_id)
    .or('transcript_status.is.null,transcript_status.in.(none,queued,pending,failed)')
    .select('id')
    .maybeSingle()
  if(claimError) return json({error:'Meeting transcription could not be claimed'},500)
  if(!claimed) return json({error:'Meeting transcription is already processing or has completed'},409)

  const {data:file,error:downloadError}=await admin.storage.from('meeting-recordings').download(storagePath)
  if(downloadError||!file) {
    await markTranscriptFailed(admin,meetingId,staff.business_id)
    return json({error:'Recording could not be read'},404)
  }

  const audioBody=new FormData()
  audioBody.append('file',file,'meeting.webm')
  audioBody.append('model','gpt-4o-transcribe')
  audioBody.append('response_format','verbose_json')
  audioBody.append('timestamp_granularities[]','segment')

  const transcriptionResponse=await fetch('https://api.openai.com/v1/audio/transcriptions',{
    method:'POST',
    headers:{Authorization:`Bearer ${openaiKey}`},
    body:audioBody,
  })
  const transcription=await transcriptionResponse.json().catch(()=>null)
  if(!transcriptionResponse.ok||!transcription?.text){
    await markTranscriptFailed(admin,meetingId,staff.business_id)
    return json({error:'Meeting transcription failed'},502)
  }

  const segments=Array.isArray(transcription.segments)
    ? transcription.segments.map((s:any,i:number)=>({
        segment_index:i,
        start_time_ms:Math.round(Number(s.start||0)*1000),
        end_time_ms:Math.round(Number(s.end||0)*1000),
        text:String(s.text||'').trim(),
        speaker:null,
        confidence:typeof s.avg_logprob==='number'?Math.max(0,Math.min(1,Math.exp(s.avg_logprob))):null,
      })).filter((s:any)=>s.text)
    : []

  let summary=''
  let keyPoints:string[]=[]
  try{
    const summaryResponse=await fetch('https://api.openai.com/v1/responses',{
      method:'POST',
      headers:{Authorization:`Bearer ${openaiKey}`,'Content-Type':'application/json'},
      body:JSON.stringify({
        model:'gpt-4o-mini',
        input:[
          {role:'system',content:[{type:'input_text',text:'Summarize a business meeting transcript. Return concise JSON with summary and key_points. Do not invent facts, decisions, owners, dates, or numbers not present in the transcript.'}]},
          {role:'user',content:[{type:'input_text',text:transcription.text}]},
        ],
        text:{format:{type:'json_schema',name:'meeting_summary',schema:{type:'object',additionalProperties:false,properties:{summary:{type:'string'},key_points:{type:'array',items:{type:'string'}}},required:['summary','key_points']}}},
      }),
    })
    const sr=await summaryResponse.json().catch(()=>null)
    const raw=sr?.output?.flatMap((o:any)=>o.content||[]).find((c:any)=>c.type==='output_text')?.text
    if(raw){const parsed=JSON.parse(raw);summary=String(parsed.summary||'');keyPoints=Array.isArray(parsed.key_points)?parsed.key_points.map(String).slice(0,12):[]}
  }catch(e){console.warn('meeting summary generation failed',e)}

  // Persist provider output through the server-only RPC. The actor ID comes
  // from the JWT verified above; the database independently rechecks membership.
  const {data:saved,error:saveError}=await admin.rpc('save_transcript',{
    p_actor_user_id:user.id,
    p_meeting_id:meetingId,
    p_full_text:String(transcription.text),
    p_language:String(transcription.language||'en'),
    p_duration_seconds:Math.round(durationSeconds),
    p_segments:segments,
    p_summary:summary,
    p_key_points:keyPoints,
  })
  if(saveError) {
    await markTranscriptFailed(admin,meetingId,staff.business_id)
    return json({error:'Transcript was generated but could not be stored'},500)
  }

  let report=null
  try{
    const {data}=await admin.rpc('generate_meeting_report',{p_meeting_id:meetingId,p_send_notifications:true})
    report=data
  }catch(e){console.warn('meeting report generation failed',e)}

  return json({
    ok:true,
    meeting_id:meetingId,
    transcript_id:saved?.transcript_id||saved?.id||null,
    segment_count:segments.length,
    summary_ready:Boolean(summary),
    report_ready:Boolean(report),
  })
})