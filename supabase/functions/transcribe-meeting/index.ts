import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}})

Deno.serve(async (req)=>{
  if(req.method==='OPTIONS') return new Response(null,{status:204,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}})
  if(req.method!=='POST') return json({error:'POST only'},405)

  const url=Deno.env.get('SUPABASE_URL')
  const serviceKey=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const openaiKey=Deno.env.get('OPENAI_API_KEY')
  if(!url||!serviceKey||!openaiKey) return json({error:'Meeting transcription is not configured'},503)

  const token=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!token) return json({error:'Unauthorized'},401)
  const admin=createClient(url,serviceKey)
  const {data:{user},error:authError}=await admin.auth.getUser(token)
  if(authError||!user) return json({error:'Unauthorized'},401)

  const parsedBody=await parseStrictJsonObject(req)
  if(!parsedBody.ok) return json({error:parsedBody.error},parsedBody.status)
  const body=parsedBody.value
  if(rejectUnknownFields(body,['meeting_id','storage_path','duration_seconds']).length) return json({error:'Unknown request fields'},400)
  if(typeof body.meeting_id!=='string'||!/^([0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})$/i.test(body.meeting_id)) return json({error:'meeting_id is invalid'},400)
  if(typeof body.storage_path!=='string'||!body.storage_path.trim()||body.storage_path.length>512||body.storage_path.includes('..')||body.storage_path.includes('\\')) return json({error:'storage_path is invalid'},400)
  const meetingId=body.meeting_id
  const storagePath=body.storage_path.trim()
  if(!storagePath.startsWith(`meetings/${meetingId}/`)) return json({error:'Recording not found'},404)
  const durationInput=body.duration_seconds===undefined?0:Number(body.duration_seconds)
  if(!Number.isFinite(durationInput)||durationInput<0||durationInput>86400) return json({error:'duration_seconds is invalid'},400)
  const durationSeconds=Math.round(durationInput)

  const {data:staffRows}=await admin.from('staff').select('id,business_id,active').eq('user_id',user.id).eq('active',true).limit(1)
  const staff=staffRows?.[0]
  if(!staff?.business_id) return json({error:'No active business membership'},403)

  const {data:meeting}=await admin.from('meetings').select('id,business_id,staff_id').eq('id',meetingId).eq('business_id',staff.business_id).maybeSingle()
  if(!meeting) return json({error:'Meeting not found'},404)

  // Tenant membership alone is not permission to access every recording in that tenant.
  // Restrict transcription to the meeting organizer or an explicitly listed staff participant.
  if (meeting.staff_id !== staff.id) {
    const {data:participation,error:participationError}=await admin.from('meeting_participants').select('id').eq('meeting_id',meetingId).eq('staff_id',staff.id).maybeSingle()
    if (participationError || !participation) return json({error:'Not authorized for this meeting'},403)
  }

  // Never let a caller use the service role to download an arbitrary object.
  // The requested path must already be registered as media for this exact meeting.
  const {data:media,error:mediaError}=await admin.from('meeting_media').select('id,scan_status,processing_status,deleted_at').eq('meeting_id',meetingId).eq('storage_path',storagePath).maybeSingle()
  if(mediaError||!media) return json({error:'Recording not found'},404)
  if(media.deleted_at!==null||media.scan_status!=='clean'||media.processing_status!=='available') {
    return json({error:'Recording is quarantined until its malware scan is clean'},409)
  }

  // Service-role downloads bypass Storage RLS. Recheck the paired capture row
  // explicitly so a clean media row cannot bypass an infected paired verdict.
  const {data:pairedCapture,error:pairedCaptureError}=await admin.from('meeting_captures')
    .select('id,business_id,scan_status,processing_status,deleted_at')
    .eq('meeting_id',meetingId).eq('storage_path',storagePath).maybeSingle()
  if(pairedCaptureError) return json({error:'Recording scan state could not be verified'},503)
  if(pairedCapture && (pairedCapture.business_id!==staff.business_id
    || pairedCapture.deleted_at!==null
    || pairedCapture.scan_status!=='clean'
    || pairedCapture.processing_status!=='available')) {
    return json({error:'Recording is quarantined until its paired capture scan is clean'},409)
  }

  const {data:file,error:downloadError}=await admin.storage.from('meeting-recordings').download(storagePath)
  if(downloadError||!file) return json({error:'Recording could not be read'},404)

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
    await admin.from('meetings').update({transcript_status:'failed'}).eq('id',meetingId)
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
        model:'gpt-5.6-luna',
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

  const {data:saved,error:saveError}=await admin.rpc('save_transcript',{
    p_meeting_id:meetingId,
    p_full_text:String(transcription.text),
    p_language:String(transcription.language||'en'),
    p_duration_seconds:Math.round(durationSeconds),
    p_segments:segments,
    p_summary:summary,
    p_key_points:keyPoints,
  })
  if(saveError) return json({error:'Transcript was generated but could not be stored'},500)

  await admin.from('meetings').update({transcript_status:'completed',transcript:String(transcription.text),summary:summary||null}).eq('id',meetingId)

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