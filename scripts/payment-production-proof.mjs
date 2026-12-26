#!/usr/bin/env node
// Provider-neutral production payment certification.
// NGN is certified through Paystack; USD is certified through Paddle.
// The script never fabricates success: provider verification + Avenize ledger + entitlement must all settle.

const SUPABASE_URL=(process.env.SUPABASE_URL||'').replace(/\/$/,'')
const SUPABASE_KEY=process.env.SUPABASE_KEY||process.env.SUPABASE_ANON_KEY||''
const SERVICE_KEY=process.env.SUPABASE_SERVICE_ROLE_KEY||''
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
  let email=process.env.E2E_EMAIL||'',password=process.env.E2E_PASSWORD||'',disposable=''
  if(INIT_ONLY&&(!email||!password))throw Error('Init-only payment proof requires a dedicated E2E_EMAIL/E2E_PASSWORD')
  if(!email||!password){
    if(!SERVICE_KEY)throw Error('Set E2E_EMAIL/E2E_PASSWORD or SUPABASE_SERVICE_ROLE_KEY')
    const stamp=Date.now();email='e2e-'+stamp+'@example.com';password='E2e!'+stamp+'aZ#x'
    const r=await jf(cfg.url+'/auth/v1/admin/users',{method:'POST',headers:{...headers,Authorization:'Bearer '+SERVICE_KEY},body:JSON.stringify({email,password,email_confirm:true,user_metadata:{source:'production_e2e'}})})
    if(!r.response.ok||!r.body?.id)throw Error('Could not provision disposable production E2E user')
    disposable=r.body.id;pass('disposable E2E account provisioned')
  }
  try{
    const session=await loginAccount(cfg,email,password),auth=session.auth
    let ref=REFERENCE
    if(!ref){
      const functionName=PROVIDER==='paddle'?'paddle-checkout':'subscription-management'
      const body=PROVIDER==='paddle'
        ?{planCode:PLAN,billingCycle:BILLING,attribution:{source:'production-proof',medium:'e2e'}}
        :{action:'createCheckout',planCode:PLAN,billingCycle:BILLING,currency:CURRENCY,attribution:{source:'production-proof',medium:'e2e'}}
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
    // Ads Gate: the server must also confirm the conversion is eligible, which
    // requires the persisted entitlement to agree with the payment. A provider
    // success alone is not allowed to certify a purchase conversion.
    if(verdict?.conversion?.eligible!==true)throw Error('Server conversion verdict is not eligible: '+JSON.stringify(verdict?.conversion??null))
    const status=await jf(cfg.url+'/functions/v1/subscription-management',{method:'POST',headers:auth,body:JSON.stringify({action:'status'})})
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
  } finally {
    if(disposable&&SERVICE_KEY)await fetch(cfg.url+'/auth/v1/admin/users/'+disposable,{method:'DELETE',headers:{...headers,Authorization:'Bearer '+SERVICE_KEY}}).catch(()=>{})
  }
}
main().catch(e=>{console.error('PAYMENT PROOF: FAIL — '+(e?.message||String(e)));process.exitCode=1})
