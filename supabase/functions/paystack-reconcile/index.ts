import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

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

  const parsedBody=await parseStrictJsonObject(req)
  if(!parsedBody.ok) return json({error:parsedBody.error},parsedBody.status,corsHeaders)
  const body=parsedBody.value
  if(rejectUnknownFields(body,['reference','planCode','billingCycle','currency','testReference']).length) return json({error:'Unknown request fields'},400,corsHeaders)
  for(const field of ['reference','planCode','billingCycle','currency','testReference']){
    if(body[field]!==undefined && typeof body[field]!=='string') return json({error:`Invalid ${field}`},400,corsHeaders)
  }
  const externalReference=String(body.reference||'').trim()
  const requestedPlan=String(body.planCode||'').trim()
  if(body.billingCycle!==undefined && body.billingCycle!=='monthly' && body.billingCycle!=='yearly') return json({error:'Invalid billing cycle'},400,corsHeaders)
  if(body.currency!==undefined && !['NGN','USD'].includes(String(body.currency).toUpperCase())) return json({error:'Invalid currency'},400,corsHeaders)
  const requestedBilling=body.billingCycle==='yearly'?'yearly':'monthly'
  const requestedCurrency=String(body.currency||'NGN').toUpperCase()==='USD'?'USD':'NGN'
  const testReference=String(body.testReference||'').trim()
  if(externalReference && testReference) return json({error:'Provide either reference or testReference, not both'},400,corsHeaders)
  if(testReference && rejectUnknownFields(body,['testReference']).length) return json({error:'Test-reference lookup accepts only testReference'},400,corsHeaders)
  if(externalReference && rejectUnknownFields(body,['reference','planCode','billingCycle','currency']).length) return json({error:'External reconciliation contains unsupported fields'},400,corsHeaders)
  if(!externalReference && !testReference && Object.keys(body).length) return json({error:'Processing reconciliation accepts an empty request body only'},400,corsHeaders)
  if(externalReference.length>100 || testReference.length>100) return json({error:'Payment reference is too long'},400,corsHeaders)
  if(requestedPlan && !['starter','team','business','pro','scale'].includes(requestedPlan)) return json({error:'Invalid plan'},400,corsHeaders)
  if(testReference){
    const providerRes=await fetch('https://api.paystack.co/transaction/verify/'+encodeURIComponent(testReference),{headers:{Authorization:`Bearer ${secret}`}})
    const providerBody=await providerRes.json().catch(()=>null)
    if(!providerRes.ok || !providerBody?.status) return json({error:'Could not verify the Paystack test reference'},502,corsHeaders)
    const p=providerBody.data||{}
    const payerEmail=String(p.customer?.email||'').trim().toLowerCase()
    const staffEmail=String((await admin.auth.admin.getUserById(user.id)).data.user?.email||'').trim().toLowerCase()
    if(payerEmail && staffEmail && payerEmail!==staffEmail) return json({error:'Test payment payer email does not match the authenticated Avenize account'},403,corsHeaders)
    return json({reference:testReference,status:String(p.status||'unknown')==='success'?'success':'not_success',providerStatus:String(p.status||'unknown'),amount:Number(p.amount||0),requestedAmount:Number(p.requested_amount||0),currency:String(p.currency||''),paidAt:p.paid_at||null,channel:p.channel||null},200,corsHeaders)
  }

  // External Paystack Shop/payment-link references are intentionally NOT
  // accepted as subscriptions by the webhook because they bypass the Avenize
  // checkout ledger. This admin-only bridge may bind one external reference
  // only when it is proven to be a genuine Avenize plan payment at the exact
  // server-side price. It never accepts a client-supplied amount.
  if(externalReference){
    if(!requestedPlan || !['starter','team','business','pro','scale'].includes(requestedPlan)) return json({error:'planCode is required for external reconciliation'},400,corsHeaders)
    const {data:basePrice,error:priceError}=await admin.rpc(requestedCurrency==='USD'?'plan_price_usd_cents':'plan_price_cents',{p_plan_code:requestedPlan,p_billing_cycle:requestedBilling})
    if(priceError || !basePrice) return json({error:'Could not resolve server-side plan price'},500,corsHeaders)
    const expectedAmount=Number(basePrice)+(requestedCurrency==='NGN'?Math.round(Number(basePrice)*0.075):0)
    const {data:existing}=await admin.from('payment_transactions').select('id,status,business_id').eq('provider','paystack').eq('provider_reference',externalReference).maybeSingle()
    if(existing) return json({error:'Reference already exists in Avenize ledger',status:existing.status},409,corsHeaders)
    const providerRes=await fetch('https://api.paystack.co/transaction/verify/'+encodeURIComponent(externalReference),{headers:{Authorization:`Bearer ${secret}`}})
    const providerBody=await providerRes.json().catch(()=>null)
    if(!providerRes.ok || !providerBody?.status) return json({error:'Could not verify external Paystack reference'},502,corsHeaders)
    const p=providerBody.data||{}
    if(String(p.status)!=='success') return json({error:'External Paystack reference is not successful',providerStatus:p.status||'unknown'},409,corsHeaders)
    const amount=Number(p.amount||0), requestedAmount=Number(p.requested_amount||0), currency=String(p.currency||'')
    if(requestedAmount!==expectedAmount || amount<expectedAmount || currency!==requestedCurrency) return json({error:'External payment does not exactly match the selected Avenize plan price',expectedAmount,requestedAmount,amount,currency},409,corsHeaders)
    const payerEmail=String(p.customer?.email||'').trim().toLowerCase()
    const staffEmail=String((await admin.auth.admin.getUserById(user.id)).data.user?.email||'').trim().toLowerCase()
    if(!payerEmail || !staffEmail || payerEmail!==staffEmail) return json({error:'External payment payer email must match the authenticated Avenize account'},403,corsHeaders)
    const reference=externalReference
    const paidAt=String(p.paid_at||new Date().toISOString())
    const {data:inserted,error:insertError}=await admin.from('payment_transactions').insert({business_id:staff.business_id,user_id:user.id,provider:'paystack',provider_reference:reference,kind:'subscription_checkout',plan_code:requestedPlan,billing_cycle:requestedBilling,amount_cents:expectedAmount,currency:requestedCurrency,status:'success',paid_at:paidAt,verified_at:new Date().toISOString(),metadata:{kind:'subscription_checkout',external_reconciliation:true,source:'paystack_external_payment_link',paystack_status:'success',payer_email:payerEmail,requested_amount:requestedAmount,amount,fees:p.fees??null,gateway_response:p.gateway_response??null}}).select('id').single()
    if(insertError) return json({error:'Could not create Avenize payment ledger entry'},500,corsHeaders)
    const planNames:Record<string,string>={starter:'Starter',team:'Team',business:'Business',pro:'Pro',scale:'Scale'}
    const next=new Date(paidAt); requestedBilling==='yearly'?next.setFullYear(next.getFullYear()+1):next.setMonth(next.getMonth()+1)
    const {data:sub,error:subError}=await admin.from('business_subscriptions').upsert({business_id:staff.business_id,provider:'paystack',plan_code:requestedPlan,plan_name:planNames[requestedPlan],status:'active',billing_cycle:requestedBilling,amount_cents:expectedAmount,currency:requestedCurrency,start_date:paidAt,next_billing_date:next.toISOString(),cancel_at_period_end:false,last_payment_reference:reference,updated_at:new Date().toISOString()},{onConflict:'business_id'}).select('id').single()
    if(subError||!sub) return json({error:'Ledger created but subscription activation failed; do not retry blindly',ledgerId:inserted.id},500,corsHeaders)
    const {data:existingPayment}=await admin.from('subscription_payments').select('id').eq('provider_payment_id',reference).maybeSingle()
    if(!existingPayment) await admin.from('subscription_payments').insert({business_id:staff.business_id,subscription_id:sub.id,provider:'paystack',provider_payment_id:reference,amount_cents:expectedAmount,currency:requestedCurrency,status:'successful',description:planNames[requestedPlan]+' plan ('+requestedBilling+')',paid_at:paidAt})
    return json({reference,status:'success',externalReconciliation:true,planCode:requestedPlan,billingCycle:requestedBilling,currency:requestedCurrency,amountCents:expectedAmount},200,corsHeaders)
  }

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
