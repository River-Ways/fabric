import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { runSarahSpecialist } from '../_shared/sarah-specialist-runtime.ts'
import { adjudicateSarahEvidence } from '../_shared/sarah-adjudication.ts'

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
    const {data:staffRows,error:staffError}=await client.from('staff').select('id,business_id').eq('user_id',u.user.id).eq('is_active',true);if(staffError)return reply({error:'Unable to resolve business membership.'},500);const memberBusinessIds=[...new Set((staffRows||[]).map((row:{business_id:string})=>row.business_id).filter(Boolean))];if(!memberBusinessIds.length)return reply({error:'No active business membership.'},403);if(memberBusinessIds.length!==1)return reply({error:'Multiple active business memberships found. Select a business first.'},409);const staff=(staffRows||[]).find((row:{business_id:string})=>row.business_id===memberBusinessIds[0]);if(!staff?.business_id)return reply({error:'No active business membership.'},403)
    const parsed=await parseStrictJsonObject(req);if(!parsed.ok)return reply({error:parsed.error},parsed.status)
    const body=parsed.value;if(rejectUnknownFields(body,['question']).length)return reply({error:'Unknown request fields'},400)
    if(typeof body.question!=='string')return reply({error:'Question is required.'},400)
    const question=body.question.trim();if(!question)return reply({error:'Question is required.'},400)
    if(question.length>2000)return reply({error:'Question too long.'},400)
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
