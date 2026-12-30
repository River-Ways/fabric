import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { hasPlatformAdminAuthorization } from '../_shared/platform-billing-authorization.ts'

const cors={ 'Content-Type':'application/json','Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS' }
const json=(b:unknown,s=200)=>new Response(JSON.stringify(b),{status:s,headers:cors})

type Currency='NGN'|'USD'
type Cycle='monthly'|'yearly'

function intervalFor(cycle:Cycle){ return cycle==='monthly'?'monthly':'annually' }

Deno.serve(async req=>{
 if(req.method==='OPTIONS') return new Response(null,{status:204,headers:cors})
 if(req.method!=='POST') return json({error:'POST only'},405)

 const url=Deno.env.get('SUPABASE_URL')!, key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, secret=Deno.env.get('PAYSTACK_SECRET_KEY')
 if(!url||!key||!secret) return json({error:'Payments are not configured'},503)

 const auth=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
 const admin=createClient(url,key)
 const {data:{user},error:authError}=await admin.auth.getUser(auth)
 if(authError||!user) return json({error:'Unauthorized'},401)

 // This endpoint mutates Avenize's GLOBAL billing catalogue and creates provider
 // plans. A tenant owner/admin is not a platform operator. Evaluate the
 // allowlist RPC with the caller's JWT so auth.uid() is the verified caller.
 const anonKey=Deno.env.get('SUPABASE_ANON_KEY')
 if(!anonKey) return json({error:'Authentication is not configured'},503)
 const userClient=createClient(url,anonKey,{global:{headers:{Authorization:'Bearer '+auth}}})
 const isPlatformAdmin=await hasPlatformAdminAuthorization(userClient)
 if(!isPlatformAdmin) return json({error:'Platform admin required'},403)

 const headers={Authorization:'Bearer '+secret,'Content-Type':'application/json'}
 const plans:any[]=[]
 for(let page=1;page<=20;page++){
   const res=await fetch('https://api.paystack.co/plan?perPage=100&page='+page,{headers})
   const body=await res.json().catch(()=>null)
   if(!res.ok||!body?.status) return json({error:'Could not list Paystack plans'},502)
   plans.push(...(body.data||[]))
   if(!body.meta||page>=Number(body.meta.pageCount||1)) break
 }

 const tiers=await admin.from('pricing_tiers').select('plan_code,display_name,is_sellable').eq('is_sellable',true).order('display_order')
 if(tiers.error) return json({error:tiers.error.message},500)

 const results:any[]=[]
 for(const currency of ['NGN','USD'] as Currency[]){
   for(const tier of tiers.data||[]){
     for(const cycle of ['monthly','yearly'] as Cycle[]){
       const {data:baseAmountResult,error:priceError}=await admin.rpc('avenize_plan_price_minor_units',{
         p_plan_code:tier.plan_code,
         p_billing_cycle:cycle,
         p_currency:currency
       })
       const baseAmount=Number(baseAmountResult)
       if(priceError||!Number.isSafeInteger(baseAmount)||baseAmount<=0) return json({error:'Could not resolve canonical pricing amount',planCode:tier.plan_code,currency,billingCycle:cycle},500)
       // The subscription checkout charges NGN VAT separately in its total.
       // Recurring Paystack plans must therefore carry the same tax-inclusive
       // amount that the checkout validates against.
       const taxAmount=currency==='NGN'?Math.round(baseAmount*0.075):0
       const amount=baseAmount+taxAmount
       if(!Number.isSafeInteger(amount)||amount<=0) return json({error:'Invalid pricing amount',planCode:tier.plan_code,currency,billingCycle:cycle},500)
       const interval=intervalFor(cycle)
       const region=currency==='NGN'?'Nigeria':'Global'
       const existing=plans.find(p=>
         String(p.currency).toUpperCase()===currency &&
         Number(p.amount)===amount &&
         String(p.interval)===interval &&
         String(p.name||'').toLowerCase().includes(String(tier.display_name).toLowerCase()) &&
         String(p.name||'').toLowerCase().includes(region.toLowerCase())
       )
       let plan=existing
       if(!plan){
         const res=await fetch('https://api.paystack.co/plan',{
           method:'POST',
           headers,
           body:JSON.stringify({
             name:'Avenize '+tier.display_name+' '+region+' '+(cycle==='monthly'?'Monthly':'Annual'),
             amount,
             interval,
             currency,
             send_invoices:false,
             send_sms:false
           })
         })
         const body=await res.json().catch(()=>null)
         if(!res.ok||!body?.status||!body?.data?.plan_code) return json({error:'Could not create Paystack plan',planCode:tier.plan_code,currency,billingCycle:cycle,message:body?.message||null},502)
         plan=body.data
         plans.push(plan)
       }
       const up=await admin.from('paystack_plan_mappings').upsert({
         plan_code:tier.plan_code,
         billing_cycle:cycle,
         currency,
         paystack_plan_code:plan.plan_code,
         amount_cents:amount,
         paystack_interval:interval,
         updated_at:new Date().toISOString()
       },{onConflict:'plan_code,billing_cycle,currency'}).select().single()
       if(up.error) return json({error:up.error.message,planCode:tier.plan_code,currency,billingCycle:cycle},500)
       results.push({planCode:tier.plan_code,billingCycle:cycle,currency,paystackPlanCode:plan.plan_code,amountCents:amount,created:!existing})
     }
   }
 }

 return json({status:'ok',results})
})
