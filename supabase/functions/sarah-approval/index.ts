import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { parseSarahExecutionAction } from '../_shared/sarah-execution.ts'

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
    const {data:staffRows,error:staffError}=await client.from('staff').select('id,business_id').eq('user_id',u.user.id).eq('is_active',true);if(staffError)return reply({error:'Unable to resolve business membership.'},500);const memberBusinessIds=[...new Set((staffRows||[]).map((row:{business_id:string})=>row.business_id).filter(Boolean))];if(!memberBusinessIds.length)return reply({error:'No active business membership.'},403);if(memberBusinessIds.length!==1)return reply({error:'Multiple active business memberships found. Select a business first.'},409);const staff=(staffRows||[]).find((row:{business_id:string})=>row.business_id===memberBusinessIds[0]);if(!staff?.business_id)return reply({error:'No active business membership.'},403)
    const parsed=await parseStrictJsonObject(req);if(!parsed.ok)return reply({error:parsed.error},parsed.status)
    const body=parsed.value
    const operation=body.operation
    if(typeof operation!=='string')return reply({error:'Unknown operation.'},400)

    if(operation==='request'){
      if(rejectUnknownFields(body,['operation','question','node_id','action','intent']).length)return reply({error:'Unknown request fields'},400)
      const question=typeof body.question==='string'?body.question.trim():''
      const nodeId=typeof body.node_id==='string'?body.node_id.trim():''
      const parsedAction=parseSarahExecutionAction(body.action)
      const intent=body.intent
      if(!question||question.length>2000||!nodeId||!parsedAction.ok||!intent||typeof intent!=='object'||Array.isArray(intent))return reply({error:'Valid question, node_id, action and intent are required.'},400)
      const intentFields=['actionType','target','affectedObject','requestedChange','risk','requiresApproval','missingFields','rationale','consequence','affects']
      if(Object.keys(intent as Record<string,unknown>).some(key=>!intentFields.includes(key)))return reply({error:'Unknown intent fields'},400)
      const intentRecord=intent as Record<string,unknown>
      if(typeof intentRecord.target!=='string'||typeof intentRecord.affectedObject!=='string'||typeof intentRecord.requestedChange!=='string'||typeof intentRecord.rationale!=='string'||typeof intentRecord.consequence!=='string'||typeof intentRecord.affects!=='string'||!Array.isArray(intentRecord.missingFields)||intentRecord.missingFields.some(value=>typeof value!=='string'))return reply({error:'Invalid action intent'},400)
      if(!['low','medium','high','critical'].includes(String(intentRecord.risk)))return reply({error:'Invalid action intent risk'},400)
      const plan=createSarahPlan({businessId:staff.business_id,userId:u.user.id,question,permissions:[],hasLiveData:true,dataSignals:['authenticated business membership']})
      const node=plan.nodes.find(n=>n.id===nodeId)
      if(!node)return reply({error:'Sarah plan node not found.'},400)
      if(!node.requiresApproval && parsedAction.action.type!=='update_deal')return reply({error:'This action does not require approval.'},400)
      if(intentRecord.requiresApproval!==true || intentRecord.actionType!==parsedAction.action.type)return reply({error:'Action intent does not match the requested approval.'},400)
      const risk=parsedAction.action.type==='update_deal'?'medium':node.risk
      const {data:runId,error}=await client.rpc('create_sarah_action_run',{p_business_id:staff.business_id,p_question:question,p_node_id:nodeId,p_action_type:parsedAction.action.type,p_action_payload:parsedAction.action,p_risk:risk,p_approval_required:true})
      if(error)throw error
      return reply({runId,status:'awaiting_approval',intent:{requiresApproval:true,actionType:parsedAction.action.type,risk},expiresAt:new Date(Date.now()+30*60*1000).toISOString()})
    }

    if(operation==='approve'){
      if(rejectUnknownFields(body,['operation','run_id']).length)return reply({error:'Unknown request fields'},400)
      const runId=typeof body.run_id==='string'?body.run_id.trim():''; if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(runId))return reply({error:'run_id is invalid.'},400)
      const {data,error}=await client.rpc('approve_sarah_action',{p_run_id:runId}); if(error)throw error
      const row=Array.isArray(data)?data[0]:data
      return reply({runId:row?.run_id||runId,status:row?.status||'approved',approverId:row?.approver_id})
    }

    if(operation==='reject'){
      if(rejectUnknownFields(body,['operation','run_id','reason']).length)return reply({error:'Unknown request fields'},400)
      const runId=typeof body.run_id==='string'?body.run_id.trim():''; if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(runId))return reply({error:'run_id is invalid.'},400)
      if(body.reason!==undefined && (typeof body.reason!=='string'||body.reason.length>500))return reply({error:'reason is invalid.'},400)
      const {data,error}=await client.rpc('reject_sarah_action',{p_run_id:runId,p_reason:typeof body.reason==='string'?body.reason.trim()||null:null}); if(error)throw error
      const row=Array.isArray(data)?data[0]:data
      return reply({runId:row?.run_id||runId,status:row?.status||'rejected',approverId:row?.approver_id})
    }

    return reply({error:'Unknown operation.'},400)
  }catch(e){console.error('[sarah-approval]',e);return reply({error:e instanceof Error?e.message:'Unable to process Sarah approval.'},400)}
})
