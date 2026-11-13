import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { resolveActiveStaffMembership } from '../_shared/active-business.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'

const H={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})

Deno.serve(async req=>{
  if(req.method==='OPTIONS')return new Response('ok',{headers:H})
  if(req.method!=='POST')return reply({error:'Method not allowed'},405)
  const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY')
  if(!url||!anon)return reply({error:'Supabase runtime is not configured.'},500)
  const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!jwt)return reply({error:'Unauthorized'},401)
  const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
  try{
    const {data:u}=await client.auth.getUser(); if(!u?.user)return reply({error:'Unauthorized'},401)
    const body=await req.json().catch(()=>null); const operation=String(body?.operation||'')
    const resolution=await resolveActiveStaffMembership(client,u.user.id,body?.business_id)
    if(!resolution.membership)return reply({error:resolution.error},resolution.status)
    const staff=resolution.membership
    if(!staff.id) return reply({error:'Sarah action approval requires a direct active staff membership in the selected business.'},403)

    if(operation==='request'){
      const question=String(body?.question||'').trim(),nodeId=String(body?.node_id||'').trim(),action=body?.action,intent=body?.intent
      if(!question||!nodeId||!action||!intent)return reply({error:'question, node_id, action and intent are required.'},400)
      const plan=createSarahPlan({businessId:staff.business_id,userId:u.user.id,question,permissions:[],hasLiveData:true,dataSignals:['authenticated business membership']})
      const node=plan.nodes.find(n=>n.id===nodeId)
      if(!node)return reply({error:'Sarah plan node not found.'},400)
      if(!intent.requiresApproval)return reply({error:'This action does not require approval.'},400)
      if(intent.actionType!==action.type)return reply({error:'Action intent does not match the requested action.'},400)
      const {data:runId,error}=await client.rpc('create_sarah_action_run',{p_business_id:staff.business_id,p_question:question,p_node_id:nodeId,p_action_type:action.type,p_action_payload:action,p_risk:intent.risk,p_approval_required:true})
      if(error)throw error
      return reply({runId,status:'awaiting_approval',intent,expiresAt:new Date(Date.now()+30*60*1000).toISOString()})
    }

    if(operation==='approve'){
      const runId=String(body?.run_id||'').trim(); if(!runId)return reply({error:'run_id is required.'},400)
      const {data:run,error:runLookupError}=await client.from('sarah_action_runs').select('id').eq('id',runId).eq('business_id',staff.business_id).maybeSingle()
      if(runLookupError||!run)return reply({error:'Sarah action run not found in the selected business.'},404)
      const {data,error}=await client.rpc('approve_sarah_action',{p_run_id:runId}); if(error)throw error
      const row=Array.isArray(data)?data[0]:data
      return reply({runId:row?.run_id||runId,status:row?.status||'approved',approverId:row?.approver_id})
    }

    if(operation==='reject'){
      const runId=String(body?.run_id||'').trim(); if(!runId)return reply({error:'run_id is required.'},400)
      const {data:run,error:runLookupError}=await client.from('sarah_action_runs').select('id').eq('id',runId).eq('business_id',staff.business_id).maybeSingle()
      if(runLookupError||!run)return reply({error:'Sarah action run not found in the selected business.'},404)
      const {data,error}=await client.rpc('reject_sarah_action',{p_run_id:runId,p_reason:body?.reason?String(body.reason).slice(0,500):null}); if(error)throw error
      const row=Array.isArray(data)?data[0]:data
      return reply({runId:row?.run_id||runId,status:row?.status||'rejected',approverId:row?.approver_id})
    }

    return reply({error:'Unknown operation.'},400)
  }catch(e){console.error('[sarah-approval]',e);return reply({error:e instanceof Error?e.message:'Unable to process Sarah approval.'},400)}
})
