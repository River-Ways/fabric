import { formatTime } from '../lib/format'
import { getActiveLocale } from '../lib/localizationRuntime'
import { useCallback, useEffect, useRef, useState } from 'react'
import { useSearchParams, Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { joinMeeting, leaveMeeting, endMeeting as endMeetingRpc, generateMeetingReport, recordMeetingJoinAttempt, recordMeetingParticipantEvent } from '../lib/businessOS'
import MeetingChatPanel from '../components/meeting/MeetingChatPanel'
import { saveMeetingDecision, saveMeetingAction, promoteMeetingActionToTask, fetchMeetingDecisions, fetchMeetingActions, type MeetingAction, type MeetingDecision } from '../lib/businessOS'
import { useToast } from '../components/Toast'
import { Camera, CameraOff, Mic, MicOff, MonitorUp, PhoneOff, Paperclip, Send, Square, MessageSquare, Loader2 } from 'lucide-react'

type Participant = { user_id:string; name:string; staff_id?:string }
type Capture = { id:string; capture_type:string; title:string|null; body:string|null; storage_path:string|null; mime_type:string|null; size_bytes:number|null; created_at:string }

type Signal = { to:string; from:string; kind:'offer'|'answer'|'candidate'; description?:RTCSessionDescriptionInit; candidate?:RTCIceCandidateInit }

const formatDuration=(seconds:number)=>{const m=Math.floor(seconds/60);const s=seconds%60;return `${m}:${s.toString().padStart(2,'0')}`}

export default function MeetingCapture(){
 const [params]=useSearchParams(); const meetingId=params.get('meeting'); const {staff,}=useAuth(); const {showToast}=useToast()
 const [meeting,setMeeting]=useState<any|null>(null); const [captures,setCaptures]=useState<Capture[]>([]); const [participants,setParticipants]=useState<Participant[]>([]); const [loading,setLoading]=useState(true)
 const [isMeetingHost,setIsMeetingHost]=useState(false); const [recordingStatus,setRecordingStatus]=useState<string>('none'); const [recordingConsentOpen,setRecordingConsentOpen]=useState(false); const [recordingConsentChecked,setRecordingConsentChecked]=useState(false)
 const [sideTab,setSideTab]=useState<'chat'|'capture'>('capture'); const [chatUnread,setChatUnread]=useState(0)
 const [micOn,setMicOn]=useState(true); const [cameraOn,setCameraOn]=useState(true); const [sharing,setSharing]=useState(false); const [recording,setRecording]=useState(false); const [recordingSeconds,setRecordingSeconds]=useState(0); const [mediaReady,setMediaReady]=useState(false); const [connectionState,setConnectionState]=useState<'online'|'offline'|'reconnecting'>('online')
 const [captureKind,setCaptureKind]=useState<'note'|'decision'|'action'>('note')
 const [decisions,setDecisions]=useState<MeetingDecision[]>([])
 const [actions,setActions]=useState<MeetingAction[]>([])
 const [note,setNote]=useState(''); const [voiceText,setVoiceText]=useState(''); const [voiceListening,setVoiceListening]=useState(false); const [remoteStreams,setRemoteStreams]=useState<Record<string,MediaStream>>({})
 const participantIdRef=useRef<string|null>(null); const recordingRef=useRef(false); const isMeetingHostRef=useRef(false); const stopRecordingRef=useRef<(skipServer?:boolean)=>Promise<boolean>>(async()=>false)
 const localVideoRef=useRef<HTMLVideoElement|null>(null); const recordingSecondsRef=useRef(0); const recordCanvasRef=useRef<HTMLCanvasElement|null>(null); const recordAnimationRef=useRef<number|null>(null); const recordAudioContextRef=useRef<AudioContext|null>(null); const recordAudioDestinationRef=useRef<MediaStreamAudioDestinationNode|null>(null); const recordAudioSourcesRef=useRef<Set<MediaStreamTrack>>(new Set()); const recordingStopResolverRef=useRef<(()=>void)|null>(null); const recordingFinalizePromiseRef=useRef<Promise<string|null>|null>(null); const localStreamRef=useRef<MediaStream|null>(null); const screenStreamRef=useRef<MediaStream|null>(null); const channelRef=useRef<any>(null); const channelConnectedRef=useRef(false); const peersRef=useRef<Record<string,RTCPeerConnection>>({}); const candidateQueueRef=useRef<Record<string,RTCIceCandidateInit[]>>({}); const remoteVideoRefs=useRef<Record<string,HTMLVideoElement|null>>({}); const recorderRef=useRef<MediaRecorder|null>(null); const recordChunks=useRef<Blob[]>([]); const recognitionRef=useRef<any>(null); const recordTimerRef=useRef<ReturnType<typeof setInterval>|null>(null)
 recordingRef.current=recording;isMeetingHostRef.current=isMeetingHost

 const load=useCallback(async()=>{
  if(!meetingId||!staff?.business_id){setLoading(false);return}
  const [{data:m,error:me},{data:c,error:ce}]=await Promise.all([
   supabase.from('meetings').select('*').eq('id',meetingId).eq('business_id',staff.business_id).single(),
   supabase.from('meeting_captures').select('*').eq('meeting_id',meetingId).eq('business_id',staff.business_id).order('created_at',{ascending:false})
  ])
  if(me){showToast('Meeting could not be loaded','error');setLoading(false);return}
  if(ce)console.error(ce)
  setMeeting(m);setRecordingStatus(m?.recording_status||'none');setIsMeetingHost(Boolean(m&&(m.staff_id===staff.id||m.created_by===staff.id)));setCaptures(c||[]);setLoading(false)
  if(meetingId){setDecisions(await fetchMeetingDecisions(meetingId));setActions(await fetchMeetingActions(meetingId))}
 },[meetingId,staff?.business_id,staff?.id,showToast])
 useEffect(()=>{void load()},[load])

 const sendSignal=useCallback(async(payload:Signal)=>{const ch=channelRef.current;if(ch)await ch.send({type:'broadcast',event:'signal',payload})},[])

 const closePeer=useCallback((userId:string)=>{peersRef.current[userId]?.close();delete peersRef.current[userId];setRemoteStreams(v=>{const n={...v};delete n[userId];return n})},[])

 const makePeer=useCallback((remote:Participant)=>{
  if(peersRef.current[remote.user_id])return peersRef.current[remote.user_id]
  const pc=new RTCPeerConnection({iceServers:[{urls:'stun:stun.l.google.com:19302'}]})
  peersRef.current[remote.user_id]=pc
  localStreamRef.current?.getTracks().forEach(track=>pc.addTrack(track,localStreamRef.current!))
  pc.ontrack=e=>{const stream=e.streams[0];if(stream)setRemoteStreams(v=>({...v,[remote.user_id]:stream}))}
  pc.onicecandidate=e=>{if(e.candidate&&staff?.user_id)void sendSignal({to:remote.user_id,from:staff.user_id,kind:'candidate',candidate:e.candidate.toJSON()})}
  pc.onconnectionstatechange=()=>{if(['failed','closed','disconnected'].includes(pc.connectionState))closePeer(remote.user_id)}
  return pc
 },[closePeer,sendSignal,staff?.user_id])

 const negotiate=useCallback(async(remote:Participant)=>{const pc=makePeer(remote);if(!pc||!staff?.user_id)return;const offer=await pc.createOffer();await pc.setLocalDescription(offer);await sendSignal({to:remote.user_id,from:staff.user_id,kind:'offer',description:pc.localDescription||offer})},[makePeer,sendSignal,staff?.user_id])

 const handleSignal=useCallback(async(sig:Signal)=>{
  if(!staff?.user_id||sig.to!==staff.user_id)return
  const remote=participants.find(p=>p.user_id===sig.from)||{user_id:sig.from,name:'Participant'}
  const pc=makePeer(remote)
  if(sig.kind==='offer'&&sig.description){await pc.setRemoteDescription(sig.description);const answer=await pc.createAnswer();await pc.setLocalDescription(answer);await sendSignal({to:sig.from,from:staff.user_id,kind:'answer',description:pc.localDescription||answer});const queued=candidateQueueRef.current[sig.from]||[];for(const c of queued)await pc.addIceCandidate(c);delete candidateQueueRef.current[sig.from]}
  if(sig.kind==='answer'&&sig.description&&pc.signalingState==='have-local-offer')await pc.setRemoteDescription(sig.description)
  if(sig.kind==='candidate'&&sig.candidate){if(pc.remoteDescription)await pc.addIceCandidate(sig.candidate);else(candidateQueueRef.current[sig.from]??=[]).push(sig.candidate)}
 },[makePeer,participants,sendSignal,staff?.user_id])

  useEffect(()=>{
   if(!meetingId||!staff?.user_id||!meeting)return
   const myId=staff.user_id
   let mounted=true
   const ch=supabase.channel(`meeting:${meetingId}`,{config:{private:true,presence:{enabled:true,key:myId}}})
   channelRef.current=ch
   channelConnectedRef.current=false
   setConnectionState(navigator.onLine?'reconnecting':'offline')
   ch.on('broadcast',{event:'signal'},({payload}:{payload:Signal})=>void handleSignal(payload))
    .on('presence',{event:'sync'},()=>{
     const state=ch.presenceState();const list:Participant[]=[]
     Object.values(state).forEach((entries:any)=>entries.forEach((e:any)=>{if(e.user_id!==myId&&!list.some(p=>p.user_id===e.user_id))list.push(e)}))
     setParticipants(list)
     list.filter(p=>myId<p.user_id).forEach(p=>void negotiate(p))
    })
    .on('broadcast',{event:'recording-status'},({payload}:{payload:{status?:string}})=>{if(payload?.status)setRecordingStatus(payload.status)})
     .on('postgres_changes',{event:'UPDATE',schema:'public',table:'meetings',filter:`id=eq.${meetingId}`},(payload:any)=>{const status=String(payload.new?.recording_status||'none');setRecordingStatus(status);if(status==='paused'&&recordingRef.current&&isMeetingHostRef.current)void stopRecordingRef.current(true)})
     .on('presence',{event:'join'},()=>{if(recordingRef.current&&isMeetingHostRef.current)void stopRecordingRef.current(true)})
    .on('presence',{event:'leave'},({key}:{key:string})=>closePeer(key))
   void recordMeetingJoinAttempt(meetingId).then(a=>{if(a?.participantId)participantIdRef.current=a.participantId})
   ch.subscribe(async status=>{
     if(status==='SUBSCRIBED'){
       channelConnectedRef.current=true
       setConnectionState('online')
       await ch.track({user_id:staff.user_id,name:staff.full_name||staff.name||staff.email||'Participant',staff_id:staff.id})
       const j=await joinMeeting(meetingId)
       if(j?.participantId){participantIdRef.current=j.participantId}
       else{setConnectionState('offline');showToast('Your meeting connection could not be registered. Reconnect and try again.','error')}
     } else if(status==='CHANNEL_ERROR'||status==='TIMED_OUT'||status==='CLOSED'){
       channelConnectedRef.current=false
       setConnectionState('offline')
     }
   })
   const onOffline=()=>{
     setConnectionState('offline')
     const pid=participantIdRef.current
     if(pid)void recordMeetingParticipantEvent(meetingId,pid,'disconnected',{reason:'browser_offline'})
   }
   const onOnline=async()=>{
     setConnectionState('reconnecting')
     const pid=participantIdRef.current
     if(pid)await recordMeetingParticipantEvent(meetingId,pid,'connection_restored',{reason:'browser_online'})
     if(!channelConnectedRef.current){
       const j=await joinMeeting(meetingId)
       if(j?.participantId){participantIdRef.current=j.participantId;setConnectionState('online')}
     }
   }
   window.addEventListener('offline',onOffline)
   window.addEventListener('online',onOnline)
   return()=>{mounted=false;window.removeEventListener('offline',onOffline);window.removeEventListener('online',onOnline);channelConnectedRef.current=false;Object.keys(peersRef.current).forEach(closePeer);void ch.untrack();void supabase.removeChannel(ch);channelRef.current=null;if(meetingId&&participantIdRef.current)void leaveMeeting(meetingId,participantIdRef.current);screenStreamRef.current?.getTracks().forEach(t=>t.stop());if(localStreamRef.current)localStreamRef.current.getTracks().forEach(t=>t.stop());if(recordTimerRef.current)clearInterval(recordTimerRef.current);if(recognitionRef.current)recognitionRef.current.stop();if(!mounted)return}
  },[closePeer,handleSignal,meeting,meetingId,negotiate,showToast,staff?.email,staff?.full_name,staff?.id,staff?.name,staff?.user_id])

 useEffect(()=>{Object.entries(remoteStreams).forEach(([id,stream])=>{const el=remoteVideoRefs.current[id];if(el&&el.srcObject!==stream)el.srcObject=stream;if(recording)addRecordAudioStream(stream)})},[remoteStreams,recording])

 const startMedia=async()=>{try{const stream=await navigator.mediaDevices.getUserMedia({audio:true,video:true});localStreamRef.current=stream;if(localVideoRef.current)localVideoRef.current.srcObject=stream;setMicOn(true);setCameraOn(true);setMediaReady(true);Object.values(peersRef.current).forEach(pc=>stream.getTracks().forEach(track=>{const sender=pc.getSenders().find(s=>s.track?.kind===track.kind);if(sender)sender.replaceTrack(track)}));}catch(e){console.error(e);setMediaReady(false);showToast('Camera and microphone permission is required for an Avenize meeting','error')}}
 useEffect(()=>{if(meeting)void startMedia();return()=>{if(recorderRef.current?.state==='recording')recorderRef.current.stop();localStreamRef.current?.getTracks().forEach(t=>t.stop())}},[meeting])



 const toggleMic=()=>{const next=!micOn;localStreamRef.current?.getAudioTracks().forEach(t=>t.enabled=next);setMicOn(next)}
 const toggleCamera=()=>{const next=!cameraOn;localStreamRef.current?.getVideoTracks().forEach(t=>t.enabled=next);setCameraOn(next)}
 const toggleScreen=async()=>{if(sharing){screenStreamRef.current?.getTracks().forEach(t=>t.stop());screenStreamRef.current=null;setSharing(false);const cam=localStreamRef.current?.getVideoTracks()[0];Object.values(peersRef.current).forEach(pc=>{const s=pc.getSenders().find(x=>x.track?.kind==='video');if(s&&cam)void s.replaceTrack(cam)});return}try{const screen=await navigator.mediaDevices.getDisplayMedia({video:true,audio:true});screenStreamRef.current=screen;const track=screen.getVideoTracks()[0];Object.values(peersRef.current).forEach(pc=>{const s=pc.getSenders().find(x=>x.track?.kind==='video');if(s)void s.replaceTrack(track)});if(localVideoRef.current)localVideoRef.current.srcObject=screen;track.onended=()=>void toggleScreen();setSharing(true)}catch(e){console.error(e)}}

 const saveCapture=async(type:'text'|'voice',body:string)=>{if(!body.trim()||!meeting||!staff?.business_id||!staff.id)return;const {data,error}=await supabase.from('meeting_captures').insert({meeting_id:meeting.id,business_id:staff.business_id,staff_id:staff.id,capture_type:type,title:type==='voice'?'Voice capture':'Meeting note',body:body.trim()}).select().single();if(error){showToast('Could not save capture','error');return}setCaptures(v=>[data,...v]);showToast('Capture saved to this meeting','success')}

 const startVoice=()=>{const W=window as any;const SR=W.SpeechRecognition||W.webkitSpeechRecognition;if(!SR){showToast('Voice capture is not supported by this browser','error');return}const r=new SR();r.continuous=true;r.interimResults=true;r.lang=getActiveLocale();r.onresult=(e:any)=>{let text='';for(let i=e.resultIndex;i<e.results.length;i++)text+=e.results[i][0].transcript;setVoiceText(text)};r.onerror=()=>setVoiceListening(false);r.onend=()=>setVoiceListening(false);recognitionRef.current=r;r.start();setVoiceListening(true)}
 const stopVoice=()=>{recognitionRef.current?.stop();setVoiceListening(false);if(voiceText.trim()){void saveCapture('voice',voiceText);setVoiceText('')}}

 const saveTypedCapture=async()=>{if(!note.trim()||!meeting||!staff?.business_id)return
  if(captureKind==='note'){void saveCapture('text',note);setNote('');return}
  if(captureKind==='decision'){const id=await saveMeetingDecision(meeting.id,note.trim());if(id){setDecisions(v=>[...v,{id,meeting_id:meeting.id,decision_text:note.trim(),rationale:null,decided_by:staff.id,timestamp_ms:null,status:'decided',created_at:new Date().toISOString()} as MeetingDecision]);setNote('');showToast('Decision recorded','success')}else{showToast('Could not record decision','error')}return}
  const id=await saveMeetingAction(meeting.id,note.trim());if(id){setActions(v=>[...v,{id,meeting_id:meeting.id,decision_id:null,task_id:null,action_text:note.trim(),assignee_id:null,due_date:null,priority:'medium',status:'open',timestamp_ms:null,created_at:new Date().toISOString()} as MeetingAction]);setNote('');showToast('Action item recorded','success')}else{showToast('Could not record action item','error')}}

 const promoteAction=async(a:MeetingAction)=>{const tid=await promoteMeetingActionToTask(a.id,a.action_text,a.assignee_id,a.due_date,a.priority);if(tid){setActions(v=>v.map(x=>x.id===a.id?{...x,status:'in_progress',task_id:tid}:x));showToast('Promoted to a task','success')}else{showToast('Could not create task','error')}}

 const addAttachment=async(file:File)=>{if(!meeting||!staff?.business_id)return;if(file.size>10*1024*1024){showToast('Attachment must be 10 MB or smaller','error');return}const path=`${meeting.id}/${crypto.randomUUID()}-${file.name.replace(/[^a-zA-Z0-9._-]/g,'_')}`;const {error:up}=await supabase.storage.from('meeting-captures').upload(path,file,{contentType:file.type||'application/octet-stream'});if(up){showToast('Attachment upload failed','error');return}const {data,error}=await supabase.from('meeting_captures').insert({meeting_id:meeting.id,business_id:staff.business_id,staff_id:staff.id,capture_type:file.type.startsWith('image/')?'image':'file',title:file.name,storage_path:path,mime_type:file.type,size_bytes:file.size}).select().single();if(error){showToast('Could not save attachment','error');return}setCaptures(v=>[data,...v]);showToast('Attachment captured in meeting','success')}

 const addRecordAudioStream=(stream:MediaStream)=>{
  const ctx=recordAudioContextRef.current,dest=recordAudioDestinationRef.current
  if(!ctx||!dest)return
  const track=stream.getAudioTracks().find(t=>t.readyState==='live')
  if(!track||recordAudioSourcesRef.current.has(track))return
  try{const source=ctx.createMediaStreamSource(new MediaStream([track]));source.connect(dest);recordAudioSourcesRef.current.add(track)}catch{}
 }
 const startRecordingMedia=async():Promise<boolean>=>{
  const stream=localStreamRef.current
  if(!stream||typeof MediaRecorder==='undefined'){showToast('Meeting recording is not supported on this device','error');return false}
  if(recorderRef.current?.state==='recording')return true
  const canvas=document.createElement('canvas');canvas.width=1280;canvas.height=720;recordCanvasRef.current=canvas
  const ctx=canvas.getContext('2d');if(!ctx){showToast('Meeting video recorder could not initialize','error');return false}
  const draw=()=>{
   ctx.fillStyle='#111827';ctx.fillRect(0,0,canvas.width,canvas.height)
   const videos=[localVideoRef.current,...Object.values(remoteVideoRefs.current)].filter(Boolean) as HTMLVideoElement[]
   const cols=videos.length<=1?1:videos.length<=4?2:3;const rows=Math.ceil(videos.length/cols);const w=canvas.width/cols;const h=canvas.height/rows
   videos.forEach((v,i)=>{if(v.readyState<2)return;const x=(i%cols)*w,y=Math.floor(i/cols)*h;try{ctx.drawImage(v,x,y,w,h)}catch{}})
   recordAnimationRef.current=requestAnimationFrame(draw)
  }
  draw()
  const videoStream=typeof canvas.captureStream==='function'?canvas.captureStream(15):stream
  const audioCtx=new AudioContext();if(audioCtx.state==='suspended')await audioCtx.resume().catch(()=>{});const audioDest=audioCtx.createMediaStreamDestination()
  recordAudioContextRef.current=audioCtx;recordAudioDestinationRef.current=audioDest;recordAudioSourcesRef.current=new Set()
  addRecordAudioStream(stream);Object.values(remoteStreams).forEach(addRecordAudioStream)
  const recordStream=new MediaStream([...videoStream.getVideoTracks(),...audioDest.stream.getAudioTracks()]);if(recordStream.getVideoTracks().length===0){showToast('Meeting video capture is not available on this device','error');await audioCtx.close().catch(()=>{});return false}
  const candidates=['video/mp4;codecs=avc1.640028,mp4a.40.2','video/mp4','video/webm;codecs=vp9,opus','video/webm;codecs=vp8,opus','video/webm'];const mime=candidates.find(type=>MediaRecorder.isTypeSupported(type))
  let r:MediaRecorder
  try{r=mime?new MediaRecorder(recordStream,{mimeType:mime}):new MediaRecorder(recordStream)}catch(e){console.error(e);showToast('This browser cannot start the meeting recorder','error');await audioCtx.close().catch(()=>{});return false}
  const resolvedMime=mime||r.mimeType||'video/webm';recordChunks.current=[]
  r.ondataavailable=e=>{if(e.data.size)recordChunks.current.push(e.data)}
  r.onerror=e=>{console.error('Meeting recorder error',e);showToast('Meeting recording failed','error')}
  r.onstop=async()=>{
   if(recordAnimationRef.current!==null)cancelAnimationFrame(recordAnimationRef.current);recordAnimationRef.current=null
   recordStream.getTracks().forEach(t=>t.stop());videoStream.getTracks().forEach(t=>t.stop());audioCtx.close().catch(()=>{})
   recordAudioContextRef.current=null;recordAudioDestinationRef.current=null;recordAudioSourcesRef.current.clear()
   if(!meeting||!staff?.id){recordingStopResolverRef.current?.();recordingStopResolverRef.current=null;return}
   const blob=new Blob(recordChunks.current,{type:resolvedMime});const {data:pathData,error:pathError}=await supabase.rpc('create_recording_upload_path',{p_meeting_id:meeting.id,p_capture_id:null,p_media_type:'recording'})
   if(pathError||!pathData){showToast('Recording upload path could not be created','error');recordingStopResolverRef.current?.();recordingStopResolverRef.current=null;return}
   const storagePath=String(pathData);const {error:up}=await supabase.storage.from('meeting-recordings').upload(storagePath,blob,{contentType:resolvedMime,upsert:false})
   if(up){showToast('Meeting recording upload failed','error');recordingStopResolverRef.current?.();recordingStopResolverRef.current=null;return}
   const duration=recordingSecondsRef.current
   // The upload already landed, so the recording is safe; but the media row is only
   // registered by this RPC. If it fails the file exists in storage with no record
   // pointing at it, which must not be reported as a clean save.
   const {data:finalized,error:finalizeError}=await supabase.rpc('finalize_recording',{p_storage_path:storagePath,p_duration_seconds:duration,p_size_bytes:blob.size,p_meeting_id:meeting.id,p_capture_id:null})
   if(finalizeError||finalized!==true){showToast('Recording uploaded, but it could not be registered — it may not appear in your recordings.','error');recordingStopResolverRef.current?.();recordingStopResolverRef.current=null;return}
   setRecordingStatus('available');void channelRef.current?.send({type:'broadcast',event:'recording-status',payload:{status:'available'}})
   recordingFinalizePromiseRef.current=Promise.resolve(storagePath);showToast('Meeting recording saved','success')
   try{const {data:sessionData}=await supabase.auth.getSession();const token=sessionData.session?.access_token
    if(token){const res=await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/transcribe-meeting`,{method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify({meeting_id:meeting.id,storage_path:storagePath,duration_seconds:duration})});if(!res.ok)console.warn('Post-meeting transcription request failed',await res.text())}
   }catch(e){console.warn('Post-meeting transcription request failed',e);showToast('Recording saved, but transcription could not be started. You can still access the recording and retry transcription later.','error')}
   recordingStopResolverRef.current?.();recordingStopResolverRef.current=null
  }
  try{r.start(1000)}catch(e){console.error(e);showToast('Meeting recording could not start','error');return false}
  recorderRef.current=r;recordingSecondsRef.current=0;setRecording(true);setRecordingSeconds(0);recordTimerRef.current=setInterval(()=>{recordingSecondsRef.current+=1;setRecordingSeconds(recordingSecondsRef.current)},1000)
   return true
 }
 const startRecording=async()=>{
  if(!isMeetingHost||!meeting?.id){showToast('Only the meeting host can start recording','error');return}
  if(!recordingConsentChecked){setRecordingConsentOpen(true);return}
  const {data,error}=await supabase.rpc('start_meeting_recording',{p_meeting_id:meeting.id,p_consent_confirmed:true})
  if(error||data!==true){showToast(error?.message||'Recording could not be started','error');return}
  setRecordingConsentOpen(false);setRecordingConsentChecked(false);setRecordingStatus('recording')
  await channelRef.current?.send({type:'broadcast',event:'recording-status',payload:{status:'recording'}})
  const started=await startRecordingMedia()
  if(!started){
   const {error:stopError}=await supabase.rpc('stop_meeting_recording',{p_meeting_id:meeting.id})
   if(stopError){
    showToast('Recording could not start and the server state could not be reset. Please retry before starting again.','error')
    setRecordingStatus('error')
    return
   }
   setRecordingStatus('paused')
   await channelRef.current?.send({type:'broadcast',event:'recording-status',payload:{status:'paused'}})
  }
 }
 const stopRecording=async(skipServer=false):Promise<boolean>=>{
  let serverConfirmed=true
  if(meetingId&&isMeetingHost&&!skipServer){
   const {error}=await supabase.rpc('stop_meeting_recording',{p_meeting_id:meetingId})
   if(error){
    serverConfirmed=false
    showToast('Recording stop could not be confirmed by the server. Refresh the meeting status before continuing.','error')
   }
  }
  if(serverConfirmed){
   setRecordingStatus('paused')
   await channelRef.current?.send({type:'broadcast',event:'recording-status',payload:{status:'paused'}})
  }else{
   setRecordingStatus('error')
  }
  // Stop local capture even when the server response is uncertain. Never
  // broadcast "paused" or allow the meeting to end until the server confirms.
  if(!recorderRef.current||recorderRef.current.state==='inactive'){
   setRecording(false)
   return serverConfirmed
  }
  await new Promise<void>(resolve=>{
   recordingStopResolverRef.current=resolve
   recorderRef.current?.stop()
   setRecording(false)
   if(recordTimerRef.current)clearInterval(recordTimerRef.current)
  })
  return serverConfirmed
 }
 stopRecordingRef.current=stopRecording
 const endMeeting=async()=>{
  if(!meetingId)return
  if(!isMeetingHost){showToast('Only the meeting host can end this meeting','error');return}
  if(recordingStatus==='error'){
   showToast('Refresh the meeting status before ending it. The server recording state is not confirmed.','error')
   return
  }
  if(recording||recordingStatus==='recording'){
   const stopped=await stopRecording()
   if(!stopped)return
  }
  const ok=await endMeetingRpc(meetingId)
  if(!ok){showToast('Meeting could not be ended. The server rejected the request.','error');return}
  try{await generateMeetingReport(meetingId,true)}catch{}
  window.location.assign(`/app/meetings/${meetingId}/report`)
 }
 const leaveMeetingRoom=async()=>{if(meetingId&&participantIdRef.current)await leaveMeeting(meetingId,participantIdRef.current);window.location.assign('/app/meetings')}

 const handleChatUnread=(n:number)=>{setChatUnread(n===0?0:n===-1?chatUnread+1:n)}
 if(loading)return <div className="min-h-screen flex items-center justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]"/></div>
 if(!meeting)return <div className="min-h-screen flex items-center justify-center p-6"><div className="text-center"><h1 className="text-xl font-semibold">Meeting not found</h1><Link to="/app/meetings" className="text-[var(--av-primary)] mt-3 inline-block">Back to Meetings</Link></div></div>

 return <div className="min-h-screen bg-[#111827] text-white flex flex-col"><header className="h-16 px-4 md:px-6 flex items-center justify-between border-b border-white/10"><div><p className="text-xs text-white/50">Avenize Meeting</p><h1 className="font-semibold truncate max-w-[45vw]">{meeting.title}</h1></div><div className="flex items-center gap-3"><span className={`text-xs ${connectionState==='online'?'text-emerald-300':connectionState==='reconnecting'?'text-amber-300':'text-red-300'}`}>{connectionState==='online'?'Connected':connectionState==='reconnecting'?'Reconnecting…':'Connection lost — attendance saved'}</span><span className="hidden md:inline text-xs text-white/60">{participants.length+1} participant{participants.length===0?'':'s'}</span>{recordingStatus==='recording'&&<span className="text-xs text-red-300">● REC {recording?formatDuration(recordingSeconds):'LIVE'}</span>}{recordingStatus==='paused'&&<span className="text-xs text-amber-300">Recording paused</span>}{recordingStatus==='error'&&<span className="text-xs text-amber-200">Recording status needs attention</span>}{isMeetingHost?<button onClick={endMeeting} className="inline-flex items-center gap-2 rounded-xl bg-red-600 px-4 py-2 text-sm font-medium"><PhoneOff size={16}/> End</button>:<button onClick={leaveMeetingRoom} className="inline-flex items-center gap-2 rounded-xl bg-white/10 px-4 py-2 text-sm font-medium"><PhoneOff size={16}/> Leave</button>}</div></header>
 {recordingStatus==='recording'&&<div className="border-b border-red-400/30 bg-red-950/70 px-4 py-2 text-center text-xs text-red-100">Recording is in progress. The host confirmed that all participants consented to audio/video recording and AI transcription.</div>}{recordingStatus==='paused'&&<div className="border-b border-amber-400/30 bg-amber-950/60 px-4 py-2 text-center text-xs text-amber-100">Recording paused. The host must confirm participant consent again before resuming.</div>}{recordingStatus==='error'&&<div role="alert" className="border-b border-amber-400/40 bg-amber-950/80 px-4 py-2 text-center text-xs text-amber-100">Avenize could not confirm that the server stopped recording. Refresh the meeting status before continuing; do not assume recording is paused.</div>}
 <main className="flex-1 grid lg:grid-cols-[1fr_360px] min-h-0"><section className="p-3 md:p-5 flex flex-col min-h-0"><div className="flex-1 grid grid-cols-2 md:grid-cols-3 gap-3 min-h-[420px]"> <div className="relative rounded-2xl overflow-hidden bg-black col-span-2"><video ref={localVideoRef} autoPlay muted playsInline className="w-full h-full object-cover"/><div className="absolute bottom-3 left-3 rounded-lg bg-black/50 px-2 py-1 text-xs">You</div></div>{Object.entries(remoteStreams).map(([id,stream])=><div key={id} className="relative rounded-2xl overflow-hidden bg-black"><video ref={el=>{remoteVideoRefs.current[id]=el;if(el)el.srcObject=stream}} autoPlay playsInline className="w-full h-full object-cover"/><div className="absolute bottom-3 left-3 rounded-lg bg-black/50 px-2 py-1 text-xs">{participants.find(p=>p.user_id===id)?.name||'Participant'}</div></div>)}{participants.length===0&&<div className="rounded-2xl border border-dashed border-white/10 flex items-center justify-center text-white/45">Waiting for participants to join…</div>}</div><div className="mt-4 flex items-center justify-center gap-2 flex-wrap"><button onClick={toggleMic} className={`p-3 rounded-full ${micOn?'bg-white/10':'bg-red-600'}`}>{micOn?<Mic size={20}/>:<MicOff size={20}/>}</button><button onClick={toggleCamera} className={`p-3 rounded-full ${cameraOn?'bg-white/10':'bg-red-600'}`}>{cameraOn?<Camera size={20}/>:<CameraOff size={20}/>}</button><button onClick={toggleScreen} className={`p-3 rounded-full ${sharing?'bg-[var(--av-primary)]':'bg-white/10'}`}><MonitorUp size={20}/></button>{isMeetingHost&&<button onClick={()=>recordingStatus==='error'?void load():recordingStatus==='recording'?void stopRecording():setRecordingConsentOpen(true)} className={`inline-flex items-center gap-2 rounded-full px-4 py-3 ${recordingStatus==='recording'?'bg-red-600':'bg-white/10'}`}>{recordingStatus==='error'?<>Check recording status</>:recordingStatus==='recording'?<><Square size={16}/> Stop recording</>:<><span className="w-3 h-3 rounded-sm bg-red-500"/> Request recording</>}</button>}</div></section>
 <aside className="bg-white text-black border-l border-black/10 flex flex-col min-h-0"><div className="border-b border-black/5 flex"><button onClick={()=>{setSideTab('chat')}} className={`flex-1 px-4 py-3 text-sm font-semibold flex items-center justify-center gap-2 ${sideTab==='chat'?'text-[var(--av-primary)] border-b-2 border-[var(--av-primary)]':'text-black/50'}`}><MessageSquare size={16}/> Chat{chatUnread>0&&<span className="rounded-full bg-red-600 text-white text-[10px] px-1.5 py-0.5">{chatUnread}</span>}</button><button onClick={()=>{setSideTab('capture')}} className={`flex-1 px-4 py-3 text-sm font-semibold ${sideTab==='capture'?'text-[var(--av-primary)] border-b-2 border-[var(--av-primary)]':'text-black/50'}`}>Capture</button></div>{sideTab==='chat'?(<MeetingChatPanel meetingId={meetingId!} businessId={staff!.business_id} visible={sideTab==='chat'} onUnread={handleChatUnread}/>):(<><div className="p-4 border-b border-black/5"><p className="text-xs text-black/50">Everything captured here stays attached to this meeting.</p></div><div className="p-4 border-b border-black/5 space-y-2"><div className="grid grid-cols-3 gap-1 rounded-xl bg-black/[0.04] p-1">{(['note','decision','action'] as const).map(k=><button key={k} onClick={()=>setCaptureKind(k)} className={`rounded-lg py-1.5 text-xs font-semibold capitalize ${captureKind===k?'bg-white shadow-sm text-[var(--av-primary)]':'text-black/50'}`}>{k==='note'?'Note':k==='decision'?'Decision':'Action item'}</button>)}</div><textarea value={note} onChange={e=>setNote(e.target.value)} rows={3} className="w-full rounded-xl border border-black/10 p-3 text-sm" placeholder={captureKind==='note'?'Capture a customer request or note…':captureKind==='decision'?'Record a decision (what was decided, and why)…':'Record an action item (what must happen next)…'}/><button onClick={()=>{void saveTypedCapture()}} disabled={!note.trim()} className="w-full rounded-xl bg-[var(--av-primary)] text-white py-2.5 text-sm font-semibold disabled:opacity-40"><Send size={15} className="inline mr-2"/>{captureKind==='note'?'Save capture':captureKind==='decision'?'Record decision':'Record action'}</button><div className="grid grid-cols-2 gap-2"><button onClick={voiceListening?stopVoice:startVoice} className={`rounded-xl border border-black/10 py-2 text-sm ${voiceListening?'bg-red-50 text-red-600':''}`}><Mic size={15} className="inline mr-1"/>{voiceListening?'Stop voice':'Voice capture'}</button><label className="rounded-xl border border-black/10 py-2 text-sm text-center cursor-pointer"><Paperclip size={15} className="inline mr-1"/>Attach<input type="file" className="hidden" onChange={e=>{const f=e.target.files?.[0];if(f)void addAttachment(f);e.currentTarget.value=''}}/></label></div>{voiceText&&<div className="rounded-xl bg-black/[0.03] p-3 text-xs text-black/60">{voiceText}</div>}</div><div className="flex-1 overflow-y-auto p-4"><div className="flex items-center justify-between mb-3"><h3 className="text-sm font-semibold">Meeting captures</h3><span className="text-xs text-black/40">{captures.length}</span></div>{captures.length===0?<p className="text-xs text-black/40">No captures yet.</p>:<div className="space-y-2">{captures.map(c=><div key={c.id} className="rounded-xl border border-black/5 bg-[#F8F9FA] p-3"><div className="flex items-center justify-between gap-2"><span className="text-[10px] uppercase tracking-wide text-[var(--av-primary)]">{c.capture_type}</span><span className="text-[10px] text-black/35">{formatTime(c.created_at)}</span></div><p className="text-sm font-medium mt-1">{c.title||'Capture'}</p>{c.body&&<p className="text-xs text-black/60 mt-1 whitespace-pre-wrap">{c.body}</p>}{c.storage_path&&<p className="text-[10px] text-black/40 mt-1">Attachment stored securely</p>}</div>)}</div>}

{(decisions.length>0||actions.length>0)&&<div className="border-t border-black/5 p-4 space-y-3">
{decisions.length>0&&<div><h3 className="text-sm font-semibold mb-2">Decisions ({decisions.length})</h3><div className="space-y-1.5">{decisions.map(d=><div key={d.id} className="rounded-xl border border-black/5 bg-[#F8F9FA] p-3"><p className="text-sm">{d.decision_text}</p><span className="text-[10px] text-black/40">{formatTime(d.created_at)}</span></div>)}</div></div>}
{actions.length>0&&<div><h3 className="text-sm font-semibold mb-2">Action items ({actions.length})</h3><div className="space-y-1.5">{actions.map(a=><div key={a.id} className="rounded-xl border border-black/5 bg-[#F8F9FA] p-3"><div className="flex items-start justify-between gap-2"><p className="text-sm flex-1">{a.action_text}</p>{a.task_id?<span className="text-[10px] text-[var(--av-success)] font-semibold whitespace-nowrap">Task created</span>:<button onClick={()=>void promoteAction(a)} className="text-[10px] font-semibold text-[var(--av-primary)] whitespace-nowrap">Promote to task</button>}</div></div>)}</div></div>}
</div>}
</div></>)}</aside></main>{recordingConsentOpen&&isMeetingHost&&<div className="fixed inset-0 z-[100] flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"><div role="dialog" aria-modal="true" aria-labelledby="meeting-recording-consent-title" className="w-full max-w-lg rounded-2xl bg-white p-6 text-black shadow-2xl"><h2 id="meeting-recording-consent-title" className="text-lg font-semibold">Before recording this meeting</h2><p className="mt-2 text-sm leading-relaxed text-black/65">Recording captures the meeting audio and video and sends it for transcription and an AI-generated summary. Do not proceed until every current participant has agreed.</p><label className="mt-5 flex items-start gap-3 rounded-xl bg-black/[0.04] p-3 text-sm"><input type="checkbox" className="mt-1" checked={recordingConsentChecked} onChange={e=>setRecordingConsentChecked(e.target.checked)}/><span>I have informed every current participant and obtained their consent to audio/video recording and AI transcription.</span></label><div className="mt-5 flex justify-end gap-2"><button onClick={()=>{setRecordingConsentOpen(false);setRecordingConsentChecked(false)}} className="rounded-xl border border-black/10 px-4 py-2 text-sm">Cancel</button><button disabled={!recordingConsentChecked} onClick={()=>void startRecording()} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-white disabled:opacity-40">Confirm and start recording</button></div></div></div>}</div>
}