import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { createSarahPlan } from "../_shared/sarah-orchestrator.ts"
import { routeSarahSpecialist } from "../_shared/sarah-specialists.ts"
import { recallSarahMemory, memoryContext } from "../_shared/sarah-memory.ts"
import { resolveSarahSkill } from "../_shared/sarah-skill-routing.ts"
const H={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:H}); if(req.method!=='POST')return reply({error:'Method not allowed'},405)
 const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY');if(!url||!anon)return reply({error:'Supabase runtime is not configured.'},500)
 const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'');if(!jwt)return reply({error:'Unauthorized'},401)
 const client=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}})
 try{
  const {data:userData}=await client.auth.getUser();const user=userData?.user;if(!user)return reply({error:'Unauthorized'},401)
  const {data:staff}=await client.from('staff').select('id,business_id').eq('user_id',user.id).limit(1).maybeSingle();if(!staff?.business_id)return reply({error:'No business membership.'},403)
  let body:{question?:unknown;permissions?:unknown};try{body=await req.json()}catch{return reply({error:'Invalid JSON'},400)}
  const question=String(body.question||'').trim();if(!question)return reply({error:'Ask Sarah what you want to accomplish.'},400);if(question.length>2000)return reply({error:'Question too long.'},400)
  const permissions=Array.isArray(body.permissions)?body.permissions.filter((x):x is string=>typeof x==='string').slice(0,100):[]
  const specialist=routeSarahSpecialist(question)
  const [memories,skill]=await Promise.all([recallSarahMemory(client,staff.business_id,question),resolveSarahSkill(client,staff.business_id,specialist,question)])
  const plan=createSarahPlan({businessId:staff.business_id,userId:user.id,question,permissions,hasLiveData:true,dataSignals:['authenticated business membership'],memoryContext:memoryContext(memories),skill})
  return reply({assistant:'Sarah',planner:'avenize-native',plan,memoryCount:memories.length,skill})
 }catch(error){console.error('[sarah-plan]',error);return reply({error:'Unable to create a Sarah plan.'},500)}
})