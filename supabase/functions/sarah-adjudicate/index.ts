import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { runSarahSpecialist } from '../_shared/sarah-specialist-runtime.ts'
import { adjudicateSarahEvidence } from '../_shared/sarah-adjudication.ts'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const reply=(body:unknown,status=200,req?:Request)=>{const headers=req?getCorsHeaders(req):getCorsHeaders(new Request('https://avenize.com'));return new Response(JSON.stringify(body),{status,headers:{...headers,'Content-Type':'application/json','Cache-Control':'no-store'}})}
Deno.serve(async req=>{
  if(!isAllowedOrigin(req)) return reply({error:'Origin not allowed'},403,req)
  const cors=getCorsHeaders(req)
  if(req.method==='OPTIONS') return new Response(null,{status:204,headers:cors})
  if(req.method!=='POST') return reply({error:'Method not allowed'},405,req)
  const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if(!url||!anon) return reply({error:'Supabase runtime is not configured.'},500,req)
  const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!jwt) return reply({error:'Unauthorized'},401,req)
  const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
  try{
    const {data:u}=await client.auth.getUser(); if(!u?.user) return reply({error:'Unauthorized'},401,req)
    const {data:staff}=await client.from('staff').select('business_id,id').eq('user_id',u.user.id).eq('is_active',true).limit(1).maybeSingle()
    if(!staff?.business_id) return reply({error:'No active business membership.'},403,req)
    const body=await req.json().catch(()=>null); const question=String(body?.question||'').trim()
    if(!question) return reply({error:'Question is required.'},400,req)
    if(question.length>2000) return reply({error:'Question too long.'},400,req)
    const plan=createSarahPlan({businessId:staff.business_id,userId:u.user.id,question,permissions:[],hasLiveData:true,dataSignals:['authenticated business membership']})
    const delegate=plan.nodes.find(node=>node.id==='delegate')
    if(!delegate||!plan.specialist) return reply({status:'blocked',answer:'No specialist analysis was required for this request.'},200,req)
    const result=await runSarahSpecialist(client,plan.specialist,{businessId:staff.business_id,objective:plan.objective})
    const adjudication=adjudicateSarahEvidence(plan,result)
    if(service){
      const admin=createClient(url,service)
      await admin.from('sarah_specialist_runs').insert({business_id:staff.business_id,requester_id:u.user.id,run_id:plan.runId,specialist:plan.specialist,objective:plan.objective,status:adjudication.status,answer:adjudication.answer,claims:adjudication.claims,evidence:adjudication.evidence,limitations:adjudication.limitations,verification:adjudication.verification})
    }
    return reply({assistant:'Sarah',runId:plan.runId,specialist:plan.specialist,delegation:plan.delegation,specialistResult:result,adjudication},200,req)
  }catch(e){console.error('[sarah-adjudicate]',e);return reply({error:'Unable to adjudicate Sarah evidence.'},500,req)}
})
