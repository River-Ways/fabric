#!/usr/bin/env node
// Provider-neutral production payment certification.
// NGN is certified through Paystack; USD is certified through Paddle.
// The script never fabricates success: provider verification + Avenize ledger + entitlement must all settle.

const SUPABASE_URL=(process.env.SUPABASE_URL||'').replace(/\/$/,'')
const SUPABASE_KEY=process.env.SUPABASE_KEY||process.env.SUPABASE_ANON_KEY||''
const BUSINESS_ID=(process.env.PRODUCTION_E2E_BUSINESS_ID||'').trim()
const APP_URL=(process.env.APP_URL||'https://app.avenize.com').replace(/\/$/,'')
const CURRENCY=(process.env.PRODUCTION_E2E_CURRENCY||'NGN').toUpperCase()
const PROVIDER=CURRENCY==='USD'?'paddle':'paystack'
const PLAN=process.env.PRODUCTION_E2E_PLAN||'starter'
const BILLING=process.env.PRODUCTION_E2E_BILLING==='yearly'?'yearly':'monthly'
const TIMEOUT_MS=Number(process.env.PAYMENT_PROOF_TIMEOUT_SECONDS||600)*1000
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
async function loginAccount(cfg,email,password,businessId){
  const headers={apikey:cfg.key,'Content-Type':'application/json'}
  const login=await jf(cfg.url+'/auth/v1/token?grant_type=password',{method:'POST',headers,body:JSON.stringify({email,password})})
  const token=login.body?.access_token
  const userId=login.body?.user?.id
  if(!login.response.ok||!token||!userId)throw Error('Production E2E account could not authenticate')
  const auth={...headers,Authorization:'Bearer '+token}
  const query=new URLSearchParams({select:'business_id,role,is_active,active',user_id:`eq.${userId}`,business_id:`eq.${businessId}`,limit:'1'})
  const membership=await jf(cfg.url+'/rest/v1/staff?'+query.toString(),{headers:auth})
  const staff=Array.isArray(membership.body)?membership.body[0]:null
  if(!membership.response.ok||!staff||!(staff.is_active??staff.active??true)||!['owner','admin'].includes(String(staff.role||'').toLowerCase())){
    throw Error('Production E2E account must be an active owner/admin of PRODUCTION_E2E_BUSINESS_ID')
  }
  pass('dedicated production E2E owner/admin account authenticated for the selected business')
  return{headers,auth,userId,businessId:staff.business_id}
}
async function main(){
  const cfg=await config(),headers={apikey:cfg.key,'Content-Type':'application/json'}
  if(INIT_ONLY&&REFERENCE)throw Error('PRODUCTION_E2E_INIT_ONLY and PRODUCTION_E2E_REFERENCE cannot be used together')
  const email=process.env.E2E_EMAIL||'',password=process.env.E2E_PASSWORD||''
  if(!email||!password)throw Error('Set E2E_EMAIL and E2E_PASSWORD for a dedicated production E2E account; this proof never provisions fake production users')
  if(!BUSINESS_ID)throw Error('Set PRODUCTION_E2E_BUSINESS_ID to the exact business being certified')
  if(INIT_ONLY&&REFERENCE)throw Error('PRODUCTION_E2E_INIT_ONLY and PRODUCTION_E2E_REFERENCE cannot be used together')
    const session=await loginAccount(cfg,email,password,BUSINESS_ID),auth=session.auth
    let ref=REFERENCE
    if(!ref){
      const functionName=PROVIDER==='paddle'?'paddle-checkout':'subscription-management'
      const body=PROVIDER==='paddle'
        ?{business_id:session.businessId,planCode:PLAN,billingCycle:BILLING,attribution:{source:'production-proof',medium:'e2e'}}
        :{action:'createCheckout',business_id:session.businessId,planCode:PLAN,billingCycle:BILLING,currency:CURRENCY,attribution:{source:'production-proof',medium:'e2e'}}
      const checkout=await jf(cfg.url+'/functions/v1/'+functionName,{method:'POST',headers:auth,body:JSON.stringify(body)})
      const url=checkout.body?.authorizationUrl||checkout.body?.checkoutUrl
      ref=checkout.body?.reference
      if(!checkout.response.ok||!ref||!url)throw Error(`Canonical ${PROVIDER} checkout did not initialize: ${JSON.stringify(checkout.body)}`)
      pass(`canonical ${PROVIDER} checkout initialized: ${ref}`)
      console.log('PAYMENT PROVIDER: '+PROVIDER.toUpperCase())
      console.log('PAYMENT REFERENCE: '+ref)
      console.log('PAYMENT AUTHORIZATION URL: '+url)
      console.log('PAYMENT NEXT STEP: complete this payment, then rerun with PRODUCTION_E2E_REFERENCE='+ref)
      if(INIT_ONLY)return
    }else{
      console.log('PAYMENT PROVIDER: '+PROVIDER.toUpperCase())
      console.log('PAYMENT REFERENCE: '+ref)
      pass(`existing ${PROVIDER} reference supplied for verification`)
    }
    const verifyFunction=PROVIDER==='paddle'?'paddle-verify':'paystack-verify'
    const deadline=Date.now()+TIMEOUT_MS
    let verified=false,verdict=null
    while(Date.now()<deadline){
      const v=await jf(cfg.url+'/functions/v1/'+verifyFunction,{method:'POST',headers:auth,body:JSON.stringify({reference:ref})})
      verdict=v.body
      const st=String(v.body?.status||v.body?.transaction?.status||'')
      if(st)console.log('PAYMENT PROOF: status='+st+(v.body?.providerStatus?' providerStatus='+v.body.providerStatus:''))
      if(v.body?.success===true||st==='success'){verified=true;break}
      await sleep(5000)
    }
    if(!verified)throw Error(`${PROVIDER} verification did not reach success before timeout`)
    const status=await jf(cfg.url+'/functions/v1/subscription-management',{method:'POST',headers:auth,body:JSON.stringify({action:'status',business_id:session.businessId})})
    if(!status.response.ok)throw Error('Could not read canonical subscription/payment status: '+JSON.stringify(status.body))
    const sub=status.body?.subscription
    const transactions=Array.isArray(status.body?.transactions)?status.body.transactions:[]
    const tx=transactions.find(x=>x.provider===PROVIDER&&(x.provider_reference===ref||x.metadata?.internal_reference===ref))
      ||transactions.find(x=>x.provider_reference===ref||x.metadata?.internal_reference===ref)
    if(!sub||sub.status!=='active')throw Error('Successful payment did not activate subscription: '+JSON.stringify(sub))
    if(!tx||tx.status!=='success')throw Error('Successful payment did not settle payment ledger: '+JSON.stringify(tx))
    if(String(tx.currency).toUpperCase()!==CURRENCY||tx.plan_code!==PLAN||tx.billing_cycle!==BILLING)throw Error('Settled transaction metadata mismatch')
    const attribution = tx.metadata?.attribution
    if (!attribution || attribution.source !== 'production-proof' || attribution.medium !== 'e2e') {
      throw Error('Payment settled but production E2E attribution did not persist in the payment ledger')
    }
    if(verdict?.currency&&String(verdict.currency).toUpperCase()!==CURRENCY)throw Error('Provider verdict currency mismatch')
    pass(`${PROVIDER} success verified and Avenize ledger settled`)
    pass('subscription entitlement is active')
    pass('payment ledger matches plan, currency and billing cycle')
    pass('provider + ledger + entitlement END-TO-END PAYMENT CONVERSION PROOF COMPLETE')
  }
}
main().catch(e=>{console.error('PAYMENT PROOF: FAIL — '+(e?.message||String(e)));process.exitCode=1})
