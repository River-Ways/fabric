import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { runSarahSpecialist } from '../_shared/sarah-specialist-runtime.ts'
import { adjudicateSarahEvidence } from '../_shared/sarah-adjudication.ts'
import { resolveBusinessMembership } from '../_shared/security.ts'

const H={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})

Deno.serve(async req=>{
  if(req.method==='OPTIONS') return new Response('ok',{headers:H})
  if(req.method!=='POST') return reply({error:'Method not allowed'},405)
  const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if(!url||!anon) return reply({error:'Supabase runtime is not configured.'},500)
  const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!jwt) return reply({error:'Unauthorized'},401)
  const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
  try{
    const {data:u}=await client.auth.getUser(); if(!u?.user) return reply({error:'Unauthorized'},401)
    const body=await req.json().catch(()=>null)
    const requestedBusinessId=String(body?.business_id||body?.businessId||'').trim()||undefined
    const staff=await resolveBusinessMembership(client,u.user.id,requestedBusinessId)
    if(!staff?.business_id) return reply({error:'An unambiguous active business membership is required. Supply business_id for multi-business users.'},403)
    const question=String(body?.question||'').trim()
    if(!question) return reply({error:'Question is required.'},400)
    if(question.length>2000) return reply({error:'Question too long.'},400)
    const plan=createSarahPlan({businessId:staff.business_id,userId:u.user.id,question,permissions:[],hasLiveData:true,dataSignals:['authenticated business membership']})
    const delegate=plan.nodes.find(node=>node.id==='delegate')
    if(!delegate||!plan.specialist) return reply({status:'blocked',answer:'No specialist analysis was required for this request.'})
    const result=await runSarahSpecialist(client,plan.specialist,{businessId:staff.business_id,objective:plan.objective})
    const adjudication=adjudicateSarahEvidence(plan,result)
    if(service){
      const admin=createClient(url,service)
      await admin.from('sarah_specialist_runs').insert({business_id:staff.business_id,requester_id:u.user.id,run_id:plan.runId,specialist:plan.specialist,objective:plan.objective,status:adjudication.status,answer:adjudication.answer,claims:adjudication.claims,evidence:adjudication.evidence,limitations:adjudication.limitations,verification:adjudication.verification})
    }
    return reply({assistant:'Sarah',runId:plan.runId,specialist:plan.specialist,delegation:plan.delegation,specialistResult:result,adjudication})
  }catch(e){console.error('[sarah-adjudicate]',e);return reply({error:'Unable to adjudicate Sarah evidence.'},500)}
})
