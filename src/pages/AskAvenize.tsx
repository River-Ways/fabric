import { useEffect, useRef, useState } from 'react'
import { Sparkles, Send, Loader2, Database, RotateCcw, ShieldCheck, GitBranch } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { createSarahPlan, type SarahPlan } from '../lib/sarahOrchestrator'

interface ChatMessage { role: 'user' | 'assistant'; content: string; provider?: 'native' | 'deterministic'; sources?: string[]; confidence?: string; plan?: SarahPlan }
const SUGGESTIONS=['How is my business doing?','What should I focus on right now?','What is putting revenue at risk?','Which customers or invoices need my attention?']
const BADGES:Record<string,{label:string;icon:typeof Database}>={native:{label:'Sarah · native Avenize intelligence',icon:Sparkles},deterministic:{label:'Sarah · native live-data fallback',icon:Database}}
const NODE_LABELS:Record<string,string>={understand:'Understand', 'check-data':'Check live data', investigate:'Investigate', act:'Act', verify:'Verify'}

function PlanCard({plan}:{plan:SarahPlan}){
 return <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3 mt-3">
  <div className="flex items-center justify-between gap-3 mb-2">
   <div className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)]"><GitBranch size={13} className="text-[var(--av-primary)]"/> Sarah plan</div>
   <span className="text-[10px] uppercase tracking-wide text-[var(--av-text-muted)]">{plan.mode}</span>
  </div>
  <div className="space-y-1.5">{plan.nodes.map((node,index)=><div key={node.id} className="flex items-center gap-2 text-[11px]">
   <span className="w-5 h-5 rounded-full border border-[var(--av-border)] flex items-center justify-center text-[9px] text-[var(--av-text-muted)]">{index+1}</span>
   <span className="text-[var(--av-text)]">{NODE_LABELS[node.id] ?? node.id}</span>
   {node.requiresApproval&&<span className="ml-auto inline-flex items-center gap-1 text-[10px] text-[var(--av-text-muted)]"><ShieldCheck size={11}/> approval</span>}
  </div>)}</div>
  <div className="mt-2 pt-2 border-t border-[var(--av-border)] text-[10px] text-[var(--av-text-muted)]">{plan.approvalRequired?'A consequential step requires approval before Sarah can execute it.':'Bounded, evidence-first plan · no action is claimed complete without verification.'}</div>
 </div>
}

export default function AskAvenize(){
 const {staff}=useAuth();const {showToast}=useToast();const [messages,setMessages]=useState<ChatMessage[]>([]);const [input,setInput]=useState('');const [sending,setSending]=useState(false);const [historyLoaded,setHistoryLoaded]=useState(false);const [activePlan,setActivePlan]=useState<SarahPlan|null>(null);const bottomRef=useRef<HTMLDivElement>(null)
 useEffect(()=>{if(!staff?.business_id)return;supabase.from('copilot_messages').select('role,content,provider,sources').eq('user_id',staff.user_id).order('created_at',{ascending:false}).limit(20).then(({data})=>{if(data?.length)setMessages(data.reverse().map((m:any)=>({role:m.role,content:m.content,provider:m.provider??undefined,sources:m.sources??undefined})));setHistoryLoaded(true)})},[staff?.business_id,staff?.user_id])
 useEffect(()=>{bottomRef.current?.scrollIntoView({behavior:'smooth'})},[messages,sending])
 const ask=async(question:string)=>{const q=question.trim();if(!q||sending)return;setInput('');setSending(true);setActivePlan(null);setMessages(m=>[...m,{role:'user',content:q}]);try{
   const {data:{session}}=await supabase.auth.getSession();if(!session?.access_token){showToast('Your session has expired. Please sign in again.','error');setMessages(m=>m.slice(0,-1));return}
   let plan:SarahPlan|undefined
   try{plan=await createSarahPlan(q)}catch(e){console.warn('[sarah-plan]',e)}
   if(plan)setActivePlan(plan)
   const base=import.meta.env.VITE_SUPABASE_URL as string
   const res=await fetch(`${base}/functions/v1/ask-avenize`,{method:'POST',headers:{apikey:import.meta.env.VITE_SUPABASE_ANON_KEY as string,Authorization:`Bearer ${session.access_token}`,'Content-Type':'application/json'},body:JSON.stringify({question:q})})
   let data:any;try{data=await res.json()}catch{data={}}
   if(!res.ok||data?.error){showToast(data?.error||'Sarah could not answer right now.','error');setMessages(m=>m.slice(0,-1));return}
   setMessages(m=>[...m,{role:'assistant',content:data.answer,provider:data.provider,sources:data.sources,confidence:data.confidence,plan}])
 }catch(e){console.error('[ask-avenize]',e);showToast('Sarah could not answer right now.','error');setMessages(m=>m.slice(0,-1))}finally{setSending(false)}}
 return <div className="max-w-2xl mx-auto p-4 md:p-6 flex flex-col h-[calc(100vh-8rem)]"><div className="flex items-center justify-between mb-4"><div><h1 className="text-xl font-semibold flex items-center gap-2 text-[var(--av-text)]"><Sparkles size={20} className="text-[var(--av-primary)]"/> Sarah</h1><p className="text-sm text-[var(--av-text-muted)] mt-1">Your Avenize business operating assistant — grounded in your live business data.</p></div>{messages.length>0&&<button onClick={()=>{setMessages([]);setActivePlan(null)}} className="p-2 rounded-lg text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]" title="Clear view"><RotateCcw size={16}/></button>}</div><div className="av-card flex-1 overflow-y-auto p-4 space-y-4">{messages.length===0&&historyLoaded&&<div className="h-full flex flex-col items-center justify-center text-center space-y-4 py-8"><div className="w-12 h-12 rounded-2xl flex items-center justify-center" style={{background:'var(--av-gradient)'}}><Sparkles size={22} className="text-white"/></div><div><p className="text-sm font-medium text-[var(--av-text)]">Sarah is ready</p><p className="text-xs text-[var(--av-text-muted)] mt-1 max-w-sm">Ask what is happening, what matters most, what is at risk, or what should happen next.</p></div><div className="flex flex-wrap justify-center gap-2 max-w-md">{SUGGESTIONS.map(s=><button key={s} onClick={()=>ask(s)} className="text-xs px-3 py-2 rounded-full border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] transition">{s}</button>)}</div></div>}{messages.map((m,i)=><div key={i} className={`flex ${m.role==='user'?'justify-end':'justify-start'}`}><div className={`max-w-[85%] rounded-2xl px-4 py-3 text-sm ${m.role==='user'?'bg-[var(--av-primary)] text-white':'bg-[var(--av-surface-2)] text-[var(--av-text)]'}`}>{m.role==='assistant'&&<div className="flex items-center gap-2 mb-1.5 text-[11px] font-medium text-[var(--av-primary)]"><Sparkles size={12}/> Sarah</div>}<p className="whitespace-pre-wrap">{m.content}</p>{m.role==='assistant'&&m.plan&&<PlanCard plan={m.plan}/>} {m.role==='assistant'&&m.provider&&BADGES[m.provider]&&<div className="flex items-center gap-1.5 mt-2 pt-2 border-t border-[var(--av-border)]">{(()=>{const I=BADGES[m.provider!].icon;return <I size={11} className="text-[var(--av-text-muted)]"/>})()}<span className="text-[10px] text-[var(--av-text-muted)]">{BADGES[m.provider].label}</span></div>}</div></div>)}{sending&&<div className="flex justify-start"><div className="rounded-2xl px-4 py-3 bg-[var(--av-surface-2)] flex items-center gap-2"><Sparkles size={14} className="text-[var(--av-primary)]"/><Loader2 size={14} className="animate-spin text-[var(--av-primary)]"/><span className="text-xs text-[var(--av-text-muted)]">Sarah is planning and analysing your business…</span></div></div>}<div ref={bottomRef}/></div><form className="mt-3 flex gap-2" onSubmit={e=>{e.preventDefault();ask(input)}}><input value={input} onChange={e=>setInput(e.target.value)} placeholder="Ask Sarah about your business…" className="flex-1 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm bg-[var(--av-surface-elevated)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]" maxLength={2000}/><button type="submit" disabled={sending||!input.trim()} className="rounded-xl px-4 py-3 text-white disabled:opacity-50" style={{background:'var(--av-gradient)'}}>{sending?<Loader2 size={16} className="animate-spin"/>:<Send size={16}/>}</button></form></div>
}
