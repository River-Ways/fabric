// Sarah — Avenize's native business operating assistant.
// No external AI provider. All reasoning is generated from live Avenize data.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const SEARCH_TYPES:Record<string,string>={staff:'person',contact:'contact',lead:'contact',deal:'deal',meeting:'meeting',objective:'project',quote:'invoice',order:'invoice',task:'task',activity:'document'}
const H = {'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'}
const CAP = 100
const MEMORY_MODEL = '@cf/baai/bge-m3'

async function searchSavedBusinessMemory(query: string, businessId: string, userClient: any) {
  const accountId = Deno.env.get('CF_ACCOUNT_ID')
  const apiToken = Deno.env.get('CF_API_TOKEN')
  let semanticItems: any[] = []
  if (accountId && apiToken) {
    try {
      const response = await fetch(
        `https://api.cloudflare.com/client/v4/accounts/${accountId}/ai/run/${MEMORY_MODEL}`,
        {
          method: 'POST',
          headers: { Authorization: `Bearer ${apiToken}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ text: [query.slice(0, 2000)] }),
          signal: AbortSignal.timeout(12000),
        },
      )
      if (response.ok) {
        const payload = await response.json()
        const vector = payload?.result?.data?.[0]
        if (Array.isArray(vector) && vector.length === 1024 && !vector.some((n: unknown) => !Number.isFinite(Number(n)))) {
          const semantic = await userClient.rpc('search_business_knowledge_chunks', {
            p_business_id: businessId,
            p_query_embedding: `[${vector.map(Number).join(',')}]`,
            p_match_threshold: 0.4,
            p_match_count: 3,
          })
          if (!semantic.error && Array.isArray(semantic.data)) semanticItems = semantic.data
        }
      }
    } catch {
      // The indexed text-search fallback keeps Sarah useful without Workers AI.
    }
  }

  try {
    const textual = await userClient.rpc('search_business_knowledge_chunks_text', {
      p_business_id: businessId,
      p_query: query.slice(0, 2000),
      p_match_count: 3,
    })
    const textItems = !textual.error && Array.isArray(textual.data) ? textual.data : []
    const seen = new Set<string>()
    return [...semanticItems, ...textItems]
      .filter((item: any) => item?.source_type === 'manual_note' && typeof item.content === 'string')
      .filter((item: any) => {
        const key = String(item.chunk_id || item.source_id || '')
        if (seen.has(key)) return false
        seen.add(key)
        return true
      })
      .slice(0, 2)
  } catch {
    return semanticItems
      .filter((item: any) => item?.source_type === 'manual_note' && typeof item.content === 'string')
      .slice(0, 2)
  }
}

type Metric = {key?:string; label?:string; current_value?:number|null; target_value?:number|null; change_percent?:number|null}
type Ctx = {businessName:string|null; currency:string; state:string|null; health:number|null; metrics:Metric[]; recommendations:any[]; nba:any; overdue:number|null}
const reply=(body:any,status=200)=>new Response(JSON.stringify(body),{status,headers:{...H,'Content-Type':'application/json'}})
const text=(v:any)=>typeof v==='string'?v.replace(/\s+/g,' ').trim():''
const state=(s:string|null)=>({growing:'growing',stable:'stable',scaling:'scaling quickly',stressed:'under pressure',recovering:'recovering',at_risk:'at risk',cash_constrained:'cash-constrained',sales_constrained:'sales-constrained',capacity_constrained:'capacity-constrained',operationally_constrained:'operationally constrained',opportunity_rich:'full of opportunity',insufficient_data:'still being measured'} as Record<string,string>)[s||'']||s||'unknown'
const money=(n:number,c:string)=>`${c==='NGN'?'₦':c}${Math.round(n).toLocaleString()}`
const find=(ctx:Ctx,keys:string[])=>ctx.metrics.find(m=>keys.some(k=>`${m.key||''} ${m.label||''}`.toLowerCase().includes(k)))
const trend=(m?:Metric)=>m?.change_percent==null?'':`, ${m.change_percent>=0?'up':'down'} ${Math.abs(m.change_percent).toFixed(1)}% versus the previous period`

function priorities(ctx:Ctx){
  const p:{score:number;text:string;why:string;source:string}[]=[]
  if(ctx.health!=null&&ctx.health<50)p.push({score:100-ctx.health,text:'Stabilise the weakest part of the business before chasing expansion.',why:`health is ${Math.round(ctx.health)}/100`,source:'business health'})
  if(ctx.overdue!=null&&ctx.overdue>0)p.push({score:100,text:`Follow up on ${ctx.overdue} overdue invoice${ctx.overdue===1?'':'s'} and protect cash collection.`,why:'already-earned cash is waiting to be collected',source:'invoices'})
  const r=find(ctx,['revenue','income','sales'])
  if(r?.current_value!=null&&r.target_value!=null&&r.target_value>0){const pct=r.current_value/r.target_value*100;if(pct<70)p.push({score:90,text:'Close the revenue gap with focused sales activity rather than spreading effort across every opportunity.',why:`revenue is at ${Math.round(pct)}% of target${trend(r)}`,source:`metric:${r.key||'revenue'}`});if(pct>=100)p.push({score:60,text:'Protect the revenue momentum and identify what is driving it so the result can be repeated.',why:`revenue is at ${Math.round(pct)}% of target`,source:`metric:${r.key||'revenue'}`})}
  if(text(ctx.nba?.statement))p.push({score:95,text:text(ctx.nba.statement),why:text(ctx.nba.expectedImpact)||'current next-best-action signal',source:'next best action'})
  for(const r of ctx.recommendations.slice(0,3)){const t=text(r?.statement||r?.title);if(t)p.push({score:75,text:t,why:text(r?.reason||r?.rationale),source:'recommendation engine'})}
  return p.sort((a,b)=>b.score-a.score).slice(0,3)
}

async function reason(q:string,ctx:Ctx,userClient:any){
  const s=q.toLowerCase();const r=find(ctx,['revenue','income','sales']);const cash=find(ctx,['cashflow','cash flow','cash','net cash']);const p=priorities(ctx);const top=p[0]
  const has=(...x:string[])=>x.some(k=>s.includes(k))
  if(has('how is my business','how is the business','business doing','business health','overall health','state of my business')){
    const f:string[]=[];if(ctx.state)f.push(`The business is currently ${state(ctx.state)}`);if(ctx.health!=null)f.push(`with a health score of ${Math.round(ctx.health)}/100`);if(r?.current_value!=null)f.push(`revenue is ${money(r.current_value,ctx.currency)} this period${trend(r)}`)
    let a=f.length?f.join(' ')+'.':'I do not have enough live business data to assess health reliably.';if(top)a+=` My read: ${top.text} Why: ${top.why}.`;return {intent:'business_health',confidence:f.length?'high':'low',sources:['business health','business metrics','decision engine'],answer:a}
  }
  if(has('revenue','sales','income','earned','made')){if(r?.current_value==null)return {intent:'revenue',confidence:'low',sources:[],answer:'I do not have a reliable revenue figure in the live business data yet.'};let a=`Revenue this period is ${money(r.current_value,ctx.currency)}${trend(r)}`;if(r.target_value!=null&&r.target_value>0)a+=`. That is ${Math.round(r.current_value/r.target_value*100)}% of the ${money(r.target_value,ctx.currency)} target.`;return {intent:'revenue',confidence:'high',sources:[`metric:${r.key||'revenue'}`],answer:a}}
  if(has('cash','cash flow','cashflow','runway','money in','money out')){if(cash?.current_value==null)return {intent:'cash',confidence:'low',sources:[],answer:'I do not have enough live cash-flow data to give you a reliable cash position.'};return {intent:'cash',confidence:'high',sources:[`metric:${cash.key||'cash'}`],answer:`Net cash this period is ${money(cash.current_value,ctx.currency)}${trend(cash)}. ${ctx.overdue?`There are also ${ctx.overdue} overdue invoice${ctx.overdue===1?'':'s'}, so collections deserve attention.`:'There are no overdue invoices in the current data.'}`}}
  if(has('overdue','unpaid','who owes','receivable','outstanding invoice','invoice')){if(ctx.overdue==null)return {intent:'collections',confidence:'low',sources:[],answer:'Invoice data is not available enough for a reliable collections assessment.'};return {intent:'collections',confidence:'high',sources:['invoices','decision engine'],answer:ctx.overdue===0?'There are no overdue invoices in the current live data.':`There are ${ctx.overdue} overdue invoice${ctx.overdue===1?'':'s'}. I would make collection follow-up a priority because recovering already-earned cash is usually lower-friction than creating new demand.`}}
  if(has('what should i','what do i','priority','what next','next best','focus on','where should i')){if(!top)return {intent:'next_action',confidence:'low',sources:[],answer:'I do not have a strong enough live signal to name a priority yet. I would rather tell you that than invent one.'};return {intent:'next_action',confidence:'high',sources:[top.source],answer:`Your highest-priority move is: ${top.text} Why: ${top.why}.`}}
  if(has('risk','danger','problem','wrong','concern','revenue at risk')){const risks:string[]=[];if(ctx.overdue)risks.push(`${ctx.overdue} overdue invoice${ctx.overdue===1?'':'s'}`);if(r?.current_value!=null&&r.target_value!=null&&r.target_value>0&&r.current_value<r.target_value)risks.push(`revenue at ${Math.round(r.current_value/r.target_value*100)}% of target`);if(ctx.health!=null&&ctx.health<60)risks.push(`health score ${Math.round(ctx.health)}/100`);if(!risks.length)return {intent:'risk',confidence:'medium',sources:['decision engine'],answer:'I do not see a material risk signal in the live data I can access right now. That means the current signals are not strong enough to flag one, not that risk is impossible.'};return {intent:'risk',confidence:'high',sources:['business metrics','invoices','decision engine'],answer:`The strongest current risk signals are: ${risks.join('; ')}. I would address the highest-impact item first.`}}
  // Entity resolution — "what's happening with Acme?" must be answered with the
  // account itself, not a paragraph about it. Records come from the canonical
  // business_search RPC, so the object taxonomy, tenant scoping and ranking are
  // the same ones global search uses. Search types are mapped to user-facing
  // business-object types; technical names are never shown.
  const query = q.replace(/[?!.]+$/,'').trim()
  const entityMatch = /^(?:what'?s (?:happening|going on) with|tell me about|status of|what do we know about|show me|everything about|overview of|who is)\s+(.{2,80})$/i.exec(query)
  const bareName = !entityMatch && /^[A-Z][\w&.'-]*(?:\s+[A-Z][\w&.'-]*){0,2}$/.test(query)
  // business_search requires at least two characters, so a single-letter or
  // one-word query falls through to the normal reasoning path instead.
  if ((entityMatch || bareName) && (entityMatch ? entityMatch[1].trim() : query).length >= 2) {
    const term = (entityMatch ? entityMatch[1] : query).trim()
    let found:any = null
    try { const r = await userClient.rpc('business_search', { p_query: term, p_limit: 12 }); found = r.data } catch (error) { console.error('[ask-avenize/search]', error) }
    const results:any[] = Array.isArray(found?.results) ? found.results : []
    if (found?.authorized === false) {
      return { intent:'entity', confidence:'low', sources:[], objects:[], answer:'I could not check your business records just now. Nothing was changed.' }
    }
    if (results.length) {
      const seen = new Set<string>()
      const objects = results.slice(0,5).map((row:any) => {
        const mapped = SEARCH_TYPES[row.type] || 'document'
        return { type: mapped, title: String(row.title||''), subtitle: String(row.subtitle||'') || undefined,
          route: String(row.route||'/app'), source: { label: 'Business records' } }
      // Deduplicate identical rows without inventing any.
      }).filter((o:any) => { const k = o.type+'|'+o.title; if (seen.has(k)) return false; seen.add(k); return true })
      const primary = results.find((row:any) => Number(row.rank) === 0) || results[0]
      const others = results.length - 1
      return { intent:'entity', confidence:'high', sources:['business records'], objects,
        answer: `Here is what your live business data has on ${String(primary.title||term)}${primary.subtitle?` (${String(primary.subtitle)})`:''}. I matched ${results.length} record${results.length===1?'':'s'}${others>0?' — the closest match is shown first':''}.` }
    }
    return { intent:'entity', confidence:'low', sources:[], objects:[],
      answer: `I could not find any record matching "${term}" in your business data. If it is recorded under a different name, try that name — I would rather tell you I found nothing than invent a record.` }
  }

  const snap:string[]=[];if(ctx.state)snap.push(`state: ${state(ctx.state)}`);if(ctx.health!=null)snap.push(`health: ${Math.round(ctx.health)}/100`);if(r?.current_value!=null)snap.push(`revenue: ${money(r.current_value,ctx.currency)}${trend(r)}`);if(ctx.overdue!=null)snap.push(`overdue invoices: ${ctx.overdue}`);let a=snap.length?`Sarah's current read: ${snap.join('; ')}.`:'I do not have enough live business context to answer that reliably.';if(top)a+=` The strongest action signal is: ${top.text}`;a+=' Tell me the decision you are facing and I will break it into facts, risks and the next move.';return {intent:'business_reasoning',confidence:snap.length?'medium':'low',sources:snap.length?['live business context','decision engine']:[],answer:a}
}

Deno.serve(async(req:Request)=>{
  if(req.method==='OPTIONS')return new Response('ok',{headers:H});if(req.method!=='POST')return reply({error:'Method not allowed'},405)
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,serviceKey=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;const jwt=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'');if(!jwt)return reply({error:'Unauthorized'},401)
  const userClient=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${jwt}`}}});const service=createClient(url,serviceKey);const started=Date.now()
  try{
    const {data:ud}=await userClient.auth.getUser();const user=ud?.user;if(!user)return reply({error:'Unauthorized'},401)
    const {data:staff}=await userClient.from('staff').select('id,business_id').eq('user_id',user.id).eq('is_active',true).limit(1).maybeSingle();if(!staff?.business_id)return reply({error:'No business membership.'},403)
    let body:any;try{body=await req.json()}catch{return reply({error:'Invalid JSON'},400)};const q=String(body.question||'').trim();if(!q)return reply({error:'Ask a question.'},400);if(q.length>2000)return reply({error:'Question too long.'},400)
    const {count}=await service.from('copilot_messages').select('id',{count:'exact',head:true}).eq('business_id',staff.business_id).eq('role','user').gte('created_at',new Date(new Date().setHours(0,0,0,0)).toISOString());if((count??0)>=CAP)return reply({error:`Daily limit reached (${CAP} questions per business). Try again tomorrow.`},429)
    const [h,m,r,b,i,bs]=await Promise.allSettled([userClient.rpc('current_business_health',{p_business_id:staff.business_id}),userClient.rpc('current_metrics',{p_business_id:staff.business_id}),userClient.rpc('open_recommendations',{p_business_id:staff.business_id}),userClient.rpc('business_brain',{p_business_id:staff.business_id}),userClient.from('invoices').select('id',{count:'exact',head:true}).lt('due_date',new Date().toISOString()).in('status',['sent','overdue','partial']),userClient.from('businesses').select('name,currency').eq('id',staff.business_id).maybeSingle()])
    const hr=h.status==='fulfilled'?h.value.data:null;const ctx:Ctx={businessName:bs.status==='fulfilled'?bs.value.data?.name??null:null,currency:bs.status==='fulfilled'?bs.value.data?.currency??'NGN':'NGN',state:b.status==='fulfilled'?(b.value.data?.state?.state??b.value.data?.business_state?.state??null):null,health:(Array.isArray(hr)?hr[0]?.overall_score:hr?.overall_score)??null,metrics:m.status==='fulfilled'?(m.value.data||[]):[],recommendations:r.status==='fulfilled'?(r.value.data||[]):[],nba:b.status==='fulfilled'?(b.value.data?.next_best_action??b.value.data?.nba??null):null,overdue:i.status==='fulfilled'?(i.value.count??null):null}
    const result=await reason(q,ctx,userClient)
    const memoryItems=await searchSavedBusinessMemory(q,staff.business_id,userClient)
    if(memoryItems.length){
      const memoryText=memoryItems.map((item:any)=>`• ${text(item.title)||'Saved note'}: ${text(item.content).slice(0,700)}`).join('\n')
      result.answer+=`\n\nRelevant saved business memory (user-submitted notes; verify against current records):\n${memoryText}`
      result.sources=[...new Set([...(result.sources||[]),'saved business memory'])]
    }
    const snap={businessName:ctx.businessName,state:ctx.state,health:ctx.health,metricKeys:ctx.metrics.map(x=>x.key).slice(0,20)}
    await service.from('copilot_messages').insert([{business_id:staff.business_id,user_id:user.id,role:'user',content:q,context_snapshot:snap},{business_id:staff.business_id,user_id:user.id,role:'assistant',content:result.answer,provider:'native',sources:result.sources,intent:result.intent,context_snapshot:snap}])
    try{await service.rpc('emit_platform_activity',{p_event_type:'ai.completed',p_feature:'ask-avenize',p_business_id:staff.business_id,p_result:'completed',p_severity:'info',p_service:'edge-fn',p_correlation_id:null,p_payload:{intent:result.intent,provider:'native',duration_ms:Date.now()-started}})}catch{}
    return reply({answer:result.answer,sources:result.sources,intent:result.intent,confidence:result.confidence,provider:'native',assistant:'Sarah',objects:(result as any).objects??[]})
  }catch(e){console.error('[ask-avenize]',e);return reply({error:'Something went wrong answering that. Try again.'},500)}
})
