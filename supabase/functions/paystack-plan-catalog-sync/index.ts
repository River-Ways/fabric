import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
const cors={ 'Content-Type':'application/json','Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS' }
const json=(b:unknown,s=200)=>new Response(JSON.stringify(b),{status:s,headers:cors})
Deno.serve(async req=>{
 if(req.method==='OPTIONS') return new Response(null,{status:204,headers:cors})
 if(req.method!=='POST') return json({error:'POST only'},405)
 const url=Deno.env.get('SUPABASE_URL')!, key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, secret=Deno.env.get('PAYSTACK_SECRET_KEY')
 if(!url||!key||!secret) return json({error:'Payments are not configured'},503)
 const auth=(req.headers.get('Authorization')||'').replace(/^Bearer\\s+/i,'')
 const admin=createClient(url,key)
 const {data:{user},error:authError}=await admin.auth.getUser(auth)
 if(authError||!user) return json({error:'Unauthorized'},401)
 const {data:staff}=await admin.from('staff').select('role,business_id').eq('user_id',user.id).eq('active',true).maybeSingle()
 if(!staff?.business_id||!['owner','admin'].includes(staff.role)) return json({error:'Owner or admin required'},403)
 const headers={Authorization:'Bearer '+secret,'Content-Type':'application/json'}
 const plans:any[]=[]
 for(let page=1;page<=20;page++){
   const res=await fetch('https://api.paystack.co/plan?perPage=100&page='+page,{headers})
   const body=await res.json().catch(()=>null)
   if(!res.ok||!body?.status) return json({error:'Could not list Paystack plans'},502)
   plans.push(...(body.data||[]))
   if(!body.meta||page>=Number(body.meta.pageCount||1)) break
 }
 const tiers=await admin.from('pricing_tiers').select('plan_code,display_name,usd_monthly_cents,usd_yearly_cents').eq('is_sellable',true).order('display_order')
 if(tiers.error) return json({error:tiers.error.message},500)
 const results:any[]=[]
 for(const tier of tiers.data||[]){
   for(const cycle of ['monthly','yearly'] as const){
     const amount=Number(cycle==='monthly'?tier.usd_monthly_cents:tier.usd_yearly_cents)
     const interval=cycle==='monthly'?'monthly':'annually'
     const existing=plans.find(p=>String(p.currency).toUpperCase()==='USD'&&Number(p.amount)===amount&&String(p.interval)===interval&&String(p.name||'').toLowerCase().includes(String(tier.display_name).toLowerCase()))
     let plan=existing
     if(!plan){
       const res=await fetch('https://api.paystack.co/plan',{method:'POST',headers,body:JSON.stringify({name:'Avenize '+tier.display_name+' Global '+(cycle==='monthly'?'Monthly':'Annual'),amount,interval,currency:'USD',send_invoices:false,send_sms:false})})
       const body=await res.json().catch(()=>null)
       if(!res.ok||!body?.status||!body?.data?.plan_code) return json({error:'Could not create USD Paystack plan',planCode:tier.plan_code,billingCycle:cycle,message:body?.message||null},502)
       plan=body.data; plans.push(plan)
     }
     const up=await admin.from('paystack_plan_mappings').upsert({plan_code:tier.plan_code,billing_cycle:cycle,currency:'USD',paystack_plan_code:plan.plan_code,amount_cents:amount,paystack_interval:interval,updated_at:new Date().toISOString()},{onConflict:'plan_code,billing_cycle,currency'}).select().single()
     if(up.error) return json({error:up.error.message},500)
     results.push({planCode:tier.plan_code,billingCycle:cycle,currency:'USD',paystackPlanCode:plan.plan_code,amountCents:amount,created:!existing})
   }
 }
 return json({status:'ok',results})
})