import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { resolveBusinessMembership } from '../_shared/security.ts'

const H={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})

Deno.serve(async req=>{
  if(req.method==='OPTIONS') return new Response('ok',{headers:H})
  if(req.method!=='POST') return reply({error:'Method not allowed'},405)
  const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY')
  if(!url||!anon) return reply({error:'Supabase runtime is not configured.'},500)
  const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  if(!jwt) return reply({error:'Unauthorized'},401)
  const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
  try{
    const {data:u}=await client.auth.getUser();if(!u?.user) return reply({error:'Unauthorized'},401)
    const body=await req.json().catch(()=>null)
    const requestedBusinessId=String(body?.business_id||body?.businessId||'').trim()||undefined
    const staff=await resolveBusinessMembership(client,u.user.id,requestedBusinessId)
    if(!staff?.business_id) return reply({error:'An unambiguous active business membership is required. Supply business_id for multi-business users.'},403)
    const question=String(body?.question||'').trim()
    if(!question) return reply({error:'Question is required.'},400)
    if(question.length>2000) return reply({error:'Question too long.'},400)
    const plan=createSarahPlan({businessId:staff.business_id,userId:u.user.id,question,permissions:[],hasLiveData:true,dataSignals:['authenticated business membership']})
    const node=plan.nodes.find(item=>item.id==='delegate')
    if(!node) return reply({error:'No specialist delegation was required.'},200)
    return reply({assistant:'Sarah',planner:'avenize-native',delegation:plan.delegation,specialist:plan.specialist,nodeId:node.id,verification:node.verification})
  }catch(e){console.error('[sarah-delegate]',e);return reply({error:'Unable to create Sarah delegation.'},500)}
})
