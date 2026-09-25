import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'

const json=(body:unknown,status=200,headers:Record<string,string>=getCorsHeaders())=>new Response(JSON.stringify(body),{status,headers:{...headers,'Content-Type':'application/json'}})

serve(async(req)=>{
  const corsHeaders=getCorsHeaders(req.headers.get('Origin'))
  if(req.method==='OPTIONS') return new Response('ok',{headers:corsHeaders})
  if(req.method!=='POST') return json({error:'POST only'},405,corsHeaders)
  const url=Deno.env.get('SUPABASE_URL')!, serviceKey=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, secret=Deno.env.get('PAYSTACK_SECRET_KEY')
  if(!secret) return json({error:'Payments are not configured'},503,corsHeaders)
  const auth=(req.headers.get('Authorization')||'').replace(/^Bearer\s+/i,'')
  const admin=createClient(url,serviceKey)
  const {data:{user},error:authError}=await admin.auth.getUser(auth)
  if(authError||!user) return json({error:'Unauthorized'},401,corsHeaders)
  const {data:staff}=await admin.from('staff').select('role,business_id').eq('user_id',user.id).eq('active',true).maybeSingle()
  if(!staff?.business_id || !['owner','admin'].includes(staff.role)) return json({error:'Only a business owner or admin can reconcile payments'},403,corsHeaders)

  const {data:rows,error}=await admin.from('payment_transactions').select('id,provider_reference,status,amount_cents,currency,kind,plan_code,billing_cycle,business_id,metadata').eq('provider','paystack').eq('business_id',staff.business_id).eq('status','processing').order('created_at',{ascending:false}).limit(50)
  if(error) return json({error:error.message},500,corsHeaders)
  const results=[]
  for(const tx of rows||[]){
    try{
      const res=await fetch('https://api.paystack.co/transaction/verify/'+encodeURIComponent(tx.provider_reference),{headers:{Authorization:'Bearer '+secret}})
      const body=await res.json().catch(()=>null)
      const providerStatus=String(body?.data?.status||'unknown')
      const amount=Number(body?.data?.amount||0)
      const requestedAmount=Number(body?.data?.requested_amount||0)
      const currency=String(body?.data?.currency||'')
      const matches=requestedAmount===Number(tx.amount_cents)&&amount>=requestedAmount&&currency===tx.currency
      if(providerStatus==='success' && matches){
        const paidAt=body?.data?.paid_at||new Date().toISOString()
        const {error:e}=await admin.from('payment_transactions').update({status:'success',verified_at:new Date().toISOString(),paid_at:paidAt,metadata:{...(tx.metadata||{}),reconciled:true,provider_status:providerStatus,paystack_status:providerStatus,gateway_response:body?.data?.gateway_response??null,channel:body?.data?.channel??null,fees:body?.data?.fees??null}}).eq('id',tx.id).eq('status','processing')
        if(!e && (tx.kind==='subscription'||tx.kind==='subscription_checkout')){
          const names:Record<string,string>={starter:'Starter',team:'Team',business:'Business',pro:'Pro',scale:'Scale'}
          const cycle=tx.billing_cycle==='yearly'?'yearly':'monthly'
          const next=new Date(paidAt); cycle==='yearly'?next.setFullYear(next.getFullYear()+1):next.setMonth(next.getMonth()+1)
          const {data:sub}=await admin.from('business_subscriptions').upsert({business_id:tx.business_id,provider:'paystack',plan_code:tx.plan_code||'starter',plan_name:names[tx.plan_code||'starter']??tx.plan_code,status:'active',billing_cycle:cycle,amount_cents:tx.amount_cents,currency:tx.currency,start_date:paidAt,next_billing_date:next.toISOString(),cancel_at_period_end:false,last_payment_reference:tx.provider_reference,updated_at:new Date().toISOString()},{onConflict:'business_id'}).select('id').single()
          if(sub){
            const {data:existing}=await admin.from('subscription_payments').select('id').eq('provider_payment_id',tx.provider_reference).maybeSingle()
            if(!existing) await admin.from('subscription_payments').insert({business_id:tx.business_id,subscription_id:sub.id,provider:'paystack',provider_payment_id:tx.provider_reference,amount_cents:tx.amount_cents,currency:tx.currency,status:'successful',description:(names[tx.plan_code||'starter']??tx.plan_code)+' plan ('+cycle+')',paid_at:paidAt})
          }
          const {data:accounting}=await admin.from('payments').select('id').eq('business_id',tx.business_id).eq('reference',tx.provider_reference).maybeSingle()
          if(!accounting) await admin.from('payments').insert({business_id:tx.business_id,date:paidAt.slice(0,10),amount:Number(tx.amount_cents)/100,type:'receive',method:'paystack',description:'Paystack payment',reference:tx.provider_reference,status:'completed',allocation_status:'unallocated',provider:'paystack',currency:tx.currency,provider_reference:tx.provider_reference,payment_type:tx.kind,payment_method:'paystack',idempotency_key:'paystack:'+tx.provider_reference})
        }
        results.push({reference:tx.provider_reference,status:'success',providerStatus})
      }else if(['abandoned','failed','reversed','cancelled'].includes(providerStatus)){
        await admin.from('payment_transactions').update({status:'failed',metadata:{...(tx.metadata||{}),reconciled:true,provider_status:providerStatus},updated_at:new Date().toISOString()}).eq('id',tx.id).eq('status','processing')
        results.push({reference:tx.provider_reference,status:'failed',providerStatus})
      }else{
        results.push({reference:tx.provider_reference,status:'unchanged',providerStatus,amountMatches:matches})
      }
    }catch(error){
      results.push({reference:tx.provider_reference,status:'error',error:error instanceof Error?error.message:'unknown'})
    }
  }
  return json({checked:rows?.length||0,results},200,corsHeaders)
})
