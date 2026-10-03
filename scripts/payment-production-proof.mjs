#!/usr/bin/env node
const SUPABASE_URL=(process.env.SUPABASE_URL||'').replace(/\/$/,'')
const SUPABASE_KEY=process.env.SUPABASE_KEY||process.env.SUPABASE_ANON_KEY||''
const SERVICE_KEY=process.env.SUPABASE_SERVICE_ROLE_KEY||''
const PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY||''
const APP_URL=(process.env.APP_URL||'https://app.avenize.com').replace(/\/$/,'')
const CURRENCY=(process.env.PRODUCTION_E2E_CURRENCY||'NGN').toUpperCase()
const PLAN=process.env.PRODUCTION_E2E_PLAN||'starter'
const BILLING=process.env.PRODUCTION_E2E_BILLING==='yearly'?'yearly':'monthly'
const TIMEOUT_MS=Number(process.env.PAYMENT_PROOF_TIMEOUT_SECONDS||600)*1000
const REFUND=process.env.PRODUCTION_E2E_REFUND==='1'
const INIT_ONLY=process.env.PRODUCTION_E2E_INIT_ONLY==='1'
const REFERENCE=(process.env.PRODUCTION_E2E_REFERENCE||'').trim()
const sleep=ms=>new Promise(r=>setTimeout(r,ms))
const pass=s=>console.log('PAYMENT PROOF: PASS — '+s)
async function jf(url,init={}){const response=await fetch(url,init);const body=await response.json().catch(()=>null);return{response,body}}
async function config(){
 if(SUPABASE_URL&&SUPABASE_KEY)return{url:SUPABASE_URL,key:SUPABASE_KEY}
 const html=await fetch(APP_URL+'/app').then(r=>r.text()).catch(()=>''),bundle=html.match(/\/assets\/[A-Za-z0-9_-]+\.js/)?.[0]
 if(!bundle)throw Error('Could not discover production application bundle')
 const js=await fetch(APP_URL+bundle).then(r=>r.text()),url=js.match(/https:\/\/[0-9a-z]+\.supabase\.co/)?.[0],key=js.match(/sb_(?:publishable|anon)_[A-Za-z0-9_-]+/)?.[0]
 if(!url||!key)throw Error('Supabase production configuration unavailable')
 return{url,key}
}
async function loginAccount(cfg,email,password){
 const headers={apikey:cfg.key,'Content-Type':'application/json'}
 const login=await jf(cfg.url+'/auth/v1/token?grant_type=password',{method:'POST',headers,body:JSON.stringify({email,password})})
 const token=login.body?.access_token
 if(!login.response.ok||!token)throw Error('Production E2E account could not authenticate')
 pass('production E2E account authenticated')
 return{headers,auth:{...headers,Authorization:'Bearer '+token}}
}
async function main(){
 const cfg=await config(),headers={apikey:cfg.key,'Content-Type':'application/json'}
 if(INIT_ONLY&&REFERENCE)throw Error('PRODUCTION_E2E_INIT_ONLY and PRODUCTION_E2E_REFERENCE cannot be used together')
 if(REFUND&&!PAYSTACK_SECRET_KEY)throw Error('PRODUCTION_E2E_REFUND=1 requires PAYSTACK_SECRET_KEY')
 let email=process.env.E2E_EMAIL||'',password=process.env.E2E_PASSWORD||'',disposable=''
 if(INIT_ONLY&&(!email||!password))throw Error('Init-only payment proof requires a dedicated E2E_EMAIL/E2E_PASSWORD so the account remains available for the payment step')
 if(!email||!password){
  if(!SERVICE_KEY)throw Error('Set E2E_EMAIL/E2E_PASSWORD or SUPABASE_SERVICE_ROLE_KEY')
  const stamp=Date.now();email='e2e-'+stamp+'@example.com';password='E2e!'+stamp+'aZ#x'
  const r=await jf(cfg.url+'/auth/v1/admin/users',{method:'POST',headers:{...headers,Authorization:'Bearer '+SERVICE_KEY},body:JSON.stringify({email,password,email_confirm:true,user_metadata:{source:'production_e2e'}})})
  if(!r.response.ok||!r.body?.id)throw Error('Could not provision disposable production E2E user')
  disposable=r.body.id;pass('disposable E2E account provisioned')
 }
 const session=await loginAccount(cfg,email,password)
 const auth=session.auth
 let ref=REFERENCE
 if(!ref){
  const checkout=await jf(cfg.url+'/functions/v1/subscription-management',{method:'POST',headers:auth,body:JSON.stringify({action:'createCheckout',planCode:PLAN,billingCycle:BILLING,currency:CURRENCY,attribution:{source:'production-proof',medium:'e2e'}})})
  const url=checkout.body?.authorizationUrl
  ref=checkout.body?.reference
  if(!checkout.response.ok||!ref||!url)throw Error('Canonical Paystack checkout did not initialize: '+JSON.stringify(checkout.body))
  pass('canonical Paystack checkout initialized: '+ref)
  console.log('PAYMENT REFERENCE: '+ref)
  console.log('PAYMENT AUTHORIZATION URL: '+url)
  console.log('PAYMENT NEXT STEP: complete this Paystack payment, then rerun with PRODUCTION_E2E_REFERENCE='+ref)
  if(INIT_ONLY)return
 }else{
  console.log('PAYMENT REFERENCE: '+ref)
  pass('existing Paystack reference supplied for verification')
 }
 const deadline=Date.now()+TIMEOUT_MS
 let verified=false
 while(Date.now()<deadline){
  const v=await jf(cfg.url+'/functions/v1/paystack-verify',{method:'POST',headers:auth,body:JSON.stringify({reference:ref})})
  const st=String(v.body?.status||v.body?.transaction?.status||'')
  if(st)console.log('PAYMENT PROOF: status='+st)
  if(v.body?.success===true||st==='success'){verified=true;break}
  await sleep(5000)
 }
 if(!verified)throw Error('Paystack verification did not reach success before timeout')
 const status=await jf(cfg.url+'/functions/v1/subscription-management',{method:'POST',headers:auth,body:JSON.stringify({action:'status'})})
 const sub=status.body?.subscription,tx=(status.body?.transactions||[]).find(x=>x.provider_reference===ref)
 if(!sub||sub.status!=='active')throw Error('Successful payment did not activate subscription: '+JSON.stringify(sub))
 if(!tx||tx.status!=='success')throw Error('Successful payment did not settle payment ledger: '+JSON.stringify(tx))
 if(tx.currency!==CURRENCY||tx.plan_code!==PLAN||tx.billing_cycle!==BILLING)throw Error('Settled transaction metadata mismatch')
 pass('Paystack success verified and Avenize ledger settled')
 pass('subscription entitlement is active')
 pass('payment ledger matches plan, currency and billing cycle')
 pass('END-TO-END PAYMENT CONVERSION PROOF COMPLETE')
 if(REFUND){
  const refund=await jf('https://api.paystack.co/refund',{method:'POST',headers:{Authorization:'Bearer '+PAYSTACK_SECRET_KEY,'Content-Type':'application/json'},body:JSON.stringify({transaction:ref,customer_note:'Avenize production payment certification refund',merchant_note:'Avenize production payment certification refund'})})
  if(!refund.response.ok||refund.body?.status!==true)throw Error('Paystack refund could not be initiated: '+JSON.stringify(refund.body))
  const refundId=refund.body?.data?.id
  pass('Paystack refund queued: '+(refundId??'unknown refund id'))
  if(refundId){
   const refundDeadline=Date.now()+TIMEOUT_MS
   let refundStatus=''
   while(Date.now()<refundDeadline){
    const rr=await jf('https://api.paystack.co/refund/'+encodeURIComponent(refundId),{headers:{Authorization:'Bearer '+PAYSTACK_SECRET_KEY}})
    refundStatus=String(rr.body?.data?.status||'')
    if(refundStatus)console.log('PAYMENT REFUND: status='+refundStatus)
    if(refundStatus==='processed'||refundStatus==='failed'||refundStatus==='needs-attention')break
    await sleep(5000)
   }
   if(refundStatus!=='processed')throw Error('Paystack refund did not reach processed state: '+refundStatus)
   pass('Paystack refund processed')
  }
  const subRow=await jf(cfg.url+'/rest/v1/business_subscriptions?select=business_id&status=eq.active&limit=1',{headers:auth})
  const businessId=subRow.body?.[0]?.business_id
  if(businessId){
   const cancel=await jf(cfg.url+'/rest/v1/rpc/cancel_subscription',{method:'POST',headers:auth,body:JSON.stringify({p_business_id:businessId,p_cancel_at_period_end:false})})
   if(!cancel.response.ok)throw Error('Immediate subscription closure failed after refund: '+JSON.stringify(cancel.body))
   pass('refunded test subscription closed immediately')
  }else{
   pass('refunded test subscription already closed')
  }
 }
 if(disposable&&SERVICE_KEY)await fetch(cfg.url+'/auth/v1/admin/users/'+disposable,{method:'DELETE',headers:{...headers,Authorization:'Bearer '+SERVICE_KEY}}).catch(()=>{})
}
main().catch(e=>{console.error('PAYMENT PROOF: FAIL — '+(e?.message||String(e)));process.exitCode=1})
