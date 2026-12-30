import { createClient } from "npm:@supabase/supabase-js@^2.111.0"
import { evaluateNativeChoice } from '../_shared/native-decision.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const H={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})
type Specialist='business-intelligence'|'finance'|'sales'|'crm'|'hr'|'operations'|'marketing'|'meetings'|'customer-service'|'platform'
type Risk='low'|'medium'|'high'|'critical'
const hasAny=(v:string,t:string[])=>t.some(x=>v.includes(x))
function specialist(q:string):Specialist{
 if(hasAny(q,['ui review','user interface','interface review','imagery','product image','product imagery','visual review','visual regression','responsive review','accessibility review','browser review','chrome review','screenshot review']))return'platform'
 if(hasAny(q,['refund','invoice','cash','cashflow','cash flow','expense','profit','revenue','payment','budget','finance']))return'finance'
 if(hasAny(q,['lead','deal','pipeline','sales','quote','order','prospect','conversion']))return'sales'
 if(hasAny(q,['customer','client','contact','crm','follow up','follow-up']))return'crm'
 if(hasAny(q,['employee','staff','leave','attendance','payroll','hr','hiring','recruit']))return'hr'
 if(hasAny(q,['task','project','workflow','process','operations','operational','capacity']))return'operations'
 if(hasAny(q,['marketing','campaign','advert','ads','content','brand','acquisition']))return'marketing'
 if(hasAny(q,['meeting','transcript','minutes','agenda','recording']))return'meetings'
 if(hasAny(q,['support','ticket','complaint','issue','problem','help']))return'customer-service'
 if(hasAny(q,['bug','error','deployment','security','github','vercel','supabase','system','platform']))return'platform'
 return'business-intelligence'
}
function skillFor(s:Specialist,q:string){
 if(s==='platform'&&/ui review|user interface|interface review|imagery|product image|product imagery|visual review|visual regression|responsive review|accessibility review|browser review|chrome review|screenshot review/.test(q))return{slug:'chrome-product-review',specialist:s,objective:'Inspect the rendered Avenize experience in a real browser and verify UI, product imagery, interaction, responsiveness, accessibility, and visual regressions with evidence.',risk:'low' as Risk,approvalRequired:false,verification:'Every material finding has browser evidence; every implemented fix is re-opened at the affected route and viewport and re-tested.'}
 const map:Record<string,[string,string]>={finance:['cash-review','Review cash, payments, invoices and financial signals.'],sales:['pipeline-review','Review sales pipeline and commercial signals.'],crm:['customer-review','Review customer and relationship signals.'],hr:['workforce-review','Review workforce and people signals.'],operations:['operations-review','Review execution, projects and tasks.'],marketing:['campaign-review','Review acquisition and marketing signals.'],meetings:['meeting-review','Review meetings, transcripts and follow-up signals.'], 'business-intelligence':['business-briefing','Produce a current evidence-backed business briefing.']}
 const [slug,objective]=map[s]??map['business-intelligence']
 return{slug,specialist:s,objective,risk:'low' as Risk,approvalRequired:false,verification:'Material claims must be supported by authorized first-party evidence.'}
}
function memoryContext(rows:any[]){return rows.map(m=>{const v=m.object_text??m.object_id??'unknown';return`[${m.source_type}] ${m.subject_type}${m.subject_id?':'+m.subject_id:''} — ${m.predicate}: ${v} (confidence ${m.confidence})`})}
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:H});if(req.method!=='POST')return reply({error:'Method not allowed'},405)
 const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY');if(!url||!anon)return reply({error:'Supabase runtime is not configured.'},500)
 const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'');if(!jwt)return reply({error:'Unauthorized'},401)
 const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
 try{
  const {data:userData}=await client.auth.getUser();const user=userData?.user;if(!user)return reply({error:'Unauthorized'},401)
  const {data:staffRows,error:staffError}=await client.from('staff').select('id,business_id').eq('user_id',user.id).eq('is_active',true);if(staffError)return reply({error:'Unable to resolve business membership.'},500);const memberBusinessIds=[...new Set((staffRows||[]).map((row:{business_id:string})=>row.business_id).filter(Boolean))];if(!memberBusinessIds.length)return reply({error:'No active business membership.'},403);if(memberBusinessIds.length!==1)return reply({error:'Multiple active business memberships found. Select a business before asking Sarah to plan.'},409);const staff=(staffRows||[]).find((row:{business_id:string})=>row.business_id===memberBusinessIds[0]);if(!staff?.business_id)return reply({error:'No active business membership.'},403)
  const parsed=await parseStrictJsonObject(req);if(!parsed.ok)return reply({error:parsed.error},parsed.status)
  const body=parsed.value;if(rejectUnknownFields(body,['question']).length)return reply({error:'Unknown request fields'},400)
  if(typeof body.question!=='string')return reply({error:'Ask Sarah what you want to accomplish.'},400)
  const question=body.question.trim();if(!question)return reply({error:'Ask Sarah what you want to accomplish.'},400);if(question.length>2000)return reply({error:'Question too long.'},400)
  const q=question.toLowerCase(),sp=specialist(q),skill=skillFor(sp,q)
  const terms=q.split(/[^a-z0-9]+/).filter(Boolean).slice(0,8)
  let mq:any=client.from('ai_memory_entries').select('id,subject_type,subject_id,predicate,object_text,object_id,source_type,source_id,confidence,valid_from,valid_to,metadata,created_at').eq('business_id',staff.business_id).is('deleted_at',null).order('created_at',{ascending:false}).limit(20)
  if(terms.length)mq=mq.or(terms.map((t:string)=>`predicate.ilike.%${t}%,object_text.ilike.%${t}%`).join(','))
  const {data:memories}=await mq
  const isInvestigation=hasAny(q,['why','risk','problem','fall','dropped','declined','investigate','what is happening'])
  const isAction=hasAny(q,['create','send','update','assign','approve','close','refund','schedule','change','fix'])
  const mode=isAction?'execute':sp==='customer-service'?'support':isInvestigation?'investigate':'answer'
  const risk=(hasAny(q,['refund','payment','approve','delete','permission','close'])?'high':isAction?'medium':'low') as Risk
  const nativeDecision=evaluateNativeChoice({
   question,
   mode,
   specialist:sp,
   deterministic_risk:risk,
   is_state_changing_action:isAction,
  })
  const nativeRequiresReview=Boolean(isAction && ['review','block'].includes(nativeDecision.choice) && nativeDecision.confidence >= 0.75)
  const delegation={specialist:sp,objective:question,allowedInputs:['verified user intent','minimum relevant Avenize business data','authorized business context'],expectedOutput:sp==='platform'?'browser UI/imagery findings and verification evidence':'evidence-backed specialist findings',evidenceRequired:['source record, metric, or browser evidence for every material claim'],forbiddenActions:['invent facts','expand scope','bypass Avenize permissions']}
  const nodes:any[]=[
   {id:'understand',objective:'Classify the request and identify the business outcome.',inputs:['user request','user permissions','relevant memory'],output:'intent and success criteria',risk:'low',requiresApproval:false,dependsOn:[],verification:'intent is explicit and actionable'},
   {id:'check-data',objective:'Retrieve only live Avenize data required for the objective.',inputs:['intent','business context','relevant memory'],output:'facts and source references',risk:'low',requiresApproval:false,dependsOn:['understand'],verification:'facts come from an accessible Avenize system of record'},
   {id:'delegate',objective:`Delegate bounded analysis to the ${sp} specialist using the selected skill.`,inputs:['verified intent','minimum relevant live data','authorized memory','selected skill'],output:delegation.expectedOutput,risk:'low',requiresApproval:false,dependsOn:['check-data'],verification:skill.verification,specialist:sp}
  ]
  if(sp==='platform'&&skill.slug==='chrome-product-review')nodes.push({id:'browser-review',objective:'Inspect the rendered Avenize experience in Chrome and collect evidence for UI, imagery, responsiveness, accessibility, and visual consistency.',inputs:['target route or URL','selected review mode','rendered interface','viewport states'],output:'browser findings, screenshots/state evidence, and passed checks',risk:'low',requiresApproval:false,dependsOn:['delegate'],verification:skill.verification,specialist:'platform'})
  if(mode==='investigate')nodes.push({id:'investigate',objective:'Test explanations against live business signals.',inputs:['specialist findings','facts','metrics','relevant records'],output:'findings and evidence',risk:'low',requiresApproval:false,dependsOn:[sp==='platform'&&skill.slug==='chrome-product-review'?'browser-review':'delegate'],verification:'each material finding has supporting evidence',specialist:sp})
  if(mode==='execute'||mode==='support'){nodes.push({id:'act',objective:'Execute the smallest permitted action that achieves the requested outcome.',inputs:['verified specialist findings','user permissions','business policy','skill contract','decision signal'],output:'operation result',risk,requiresApproval:risk==='high'||Boolean(skill.approvalRequired)||nativeRequiresReview,dependsOn:[sp==='platform'&&skill.slug==='chrome-product-review'?'browser-review':'delegate'],verification:'system confirms the requested state change',specialist:sp});nodes.push({id:'verify',objective:'Verify the real system state after execution.',inputs:['operation result','system of record'],output:'verification evidence',risk:'low',requiresApproval:false,dependsOn:['act'],verification:'post-action state matches the requested outcome'})}
  const plan={runId:`sarah_${crypto.randomUUID()}`,mode,objective:question,specialist:sp,delegation,decision:{provider:'avenize-native',choice:nativeDecision.choice,confidence:nativeDecision.confidence,probabilities:nativeDecision.probabilities,reason:nativeDecision.reason},nodes,approvalRequired:nodes.some(n=>n.requiresApproval),policy:'Avenize-native decision authority; bounded delegation; skills are contracts; memory is contextual evidence only; Sarah adjudicates; evidence before completion claims',memoryContext:memoryContext(memories??[]),skill}
  return reply({assistant:'Sarah',planner:'avenize-native',plan,memoryCount:(memories??[]).length,skill})
 }catch(error){console.error('[sarah-plan]',error);return reply({error:'Unable to create a Sarah plan.'},500)}
})