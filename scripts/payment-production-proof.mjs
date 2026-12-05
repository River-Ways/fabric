#!/usr/bin/env node
// Provider-neutral production payment certification.
// This script verifies a real customer's live payment; it never creates/deletes
// production users, uses test identities, or starts a live charge without an
// explicit approval flag and real acquisition attribution.

const SUPABASE_URL=(process.env.SUPABASE_URL||'').replace(/\/$/,'')
const SUPABASE_KEY=process.env.SUPABASE_KEY||process.env.SUPABASE_ANON_KEY||''
const APP_URL=(process.env.APP_URL||'https://app.avenize.com').replace(/\/$/,'')
const CUSTOMER_EMAIL=(process.env.PRODUCTION_PAYMENT_CUSTOMER_EMAIL||'').trim()
const CUSTOMER_PASSWORD=process.env.PRODUCTION_PAYMENT_CUSTOMER_PASSWORD||''
const CUSTOMER_IS_REAL=process.env.PRODUCTION_PAYMENT_CUSTOMER_IS_REAL==='1'
const ATTRIBUTION_SOURCE=(process.env.PRODUCTION_PAYMENT_ATTRIBUTION_SOURCE||'').trim().toLowerCase()
const ATTRIBUTION_MEDIUM=(process.env.PRODUCTION_PAYMENT_ATTRIBUTION_MEDIUM||'').trim().toLowerCase()
const CURRENCY=(process.env.PRODUCTION_PAYMENT_CURRENCY||'').toUpperCase()
const PROVIDER=CURRENCY==='USD'?'paddle':'paystack'
const PLAN=(process.env.PRODUCTION_PAYMENT_PLAN||'').trim().toLowerCase()
const BILLING=(process.env.PRODUCTION_PAYMENT_BILLING||'').trim().toLowerCase()
const TIMEOUT_MS=Number(process.env.PAYMENT_PROOF_TIMEOUT_SECONDS||600)*1000
const INIT_ONLY=process.env.PRODUCTION_PAYMENT_INIT_ONLY==='1'
const REFERENCE=(process.env.PRODUCTION_PAYMENT_REFERENCE||'').trim()
const LIVE_PAYMENT_APPROVED=process.env.PRODUCTION_LIVE_PAYMENT_APPROVAL==='I_APPROVE_LIVE_PAYMENT'
const RESERVED_ATTRIBUTION=new Set(['test','e2e','qa','automation','internal','production-proof','demo'])
const RESERVED_DOMAINS=new Set(['example.com','example.org','example.net','example.test','invalid','localhost'])
const sleep=ms=>new Promise(r=>setTimeout(r,ms))
const pass=s=>console.log('PAYMENT PROOF: PASS — '+s)

function validateCustomerAndProofInputs(){
  if(!CUSTOMER_EMAIL||!CUSTOMER_PASSWORD)throw Error('Set PRODUCTION_PAYMENT_CUSTOMER_EMAIL and PRODUCTION_PAYMENT_CUSTOMER_PASSWORD for the real customer account')
  if(!CUSTOMER_IS_REAL)throw Error('Set PRODUCTION_PAYMENT_CUSTOMER_IS_REAL=1 only after confirming this is the real customer, not an E2E/test account')
  const [localPart,domain='']=CUSTOMER_EMAIL.toLowerCase().split('@')
  const reservedDomain=[...RESERVED_DOMAINS].some(value=>domain===value||domain.endsWith('.'+value))
  if(!localPart||!domain||reservedDomain||/(^|[._+-])(e2e|test|qa|automation|bot|demo)([._+-]|$)/i.test(localPart)){
    throw Error('Reserved E2E/test identities cannot satisfy production payment proof')
  }
  const reservedAttribution=value=>RESERVED_ATTRIBUTION.has(value)||/(^|[._-])(test|e2e|qa|automation|internal|production-proof|demo)([._-]|$)/.test(value)
  if(!ATTRIBUTION_SOURCE||!ATTRIBUTION_MEDIUM||reservedAttribution(ATTRIBUTION_SOURCE)||reservedAttribution(ATTRIBUTION_MEDIUM)){
    throw Error('Provide real PRODUCTION_PAYMENT_ATTRIBUTION_SOURCE and PRODUCTION_PAYMENT_ATTRIBUTION_MEDIUM; test/E2E attribution is not accepted')
  }
  if(!/^[a-z0-9][a-z0-9._-]{1,39}$/.test(ATTRIBUTION_SOURCE)||!/^[a-z0-9][a-z0-9._-]{1,39}$/.test(ATTRIBUTION_MEDIUM)){
    throw Error('Production payment attribution values must be short normalized identifiers')
  }
  if(!['NGN','USD'].includes(CURRENCY))throw Error('PRODUCTION_PAYMENT_CURRENCY must be NGN or USD')
  if(!['starter','team','business','pro','scale'].includes(PLAN))throw Error('PRODUCTION_PAYMENT_PLAN must be a supported plan code')
  if(!['monthly','yearly'].includes(BILLING))throw Error('PRODUCTION_PAYMENT_BILLING must be monthly or yearly')
  if(!REFERENCE&&!LIVE_PAYMENT_APPROVED){
    throw Error('A new live checkout requires PRODUCTION_LIVE_PAYMENT_APPROVAL=I_APPROVE_LIVE_PAYMENT after explicit customer approval')
  }
  if(INIT_ONLY&&REFERENCE)throw Error('PRODUCTION_PAYMENT_INIT_ONLY and PRODUCTION_PAYMENT_REFERENCE cannot be used together')
}
async function jf(url,init={}){const response=await fetch(url,init);const body=await response.json().catch(()=>null);return{response,body}}
async function config(){
  if(SUPABASE_URL&&SUPABASE_KEY)return{url:SUPABASE_URL,key:SUPABASE_KEY}
  const html=await fetch(APP_URL+'/app').then(r=>r.text()).catch(()=>'')
  const bundle=html.match(/\/assets\/[A-Za-z0-9_-]+\.js/)?.[0]
  if(!bundle)throw Error('Could not discover production application bundle')
  const js=await fetch(APP_URL+bundle).then(r=>r.text())
  const url=js.match(/https:\/\/[0-9a-z]+\.supabase\.co/)?.[0]
  const key=js.match(/sb_(?:publishable|anon)_[A-Za-z0-9_-]+/)?.[0]
  if(!url||!key)throw Error('Supabase production configuration unavailable')
  return{url,key}
}
async function loginAccount(cfg,email,password){
  const headers={apikey:cfg.key,'Content-Type':'application/json'}
  const login=await jf(cfg.url+'/auth/v1/token?grant_type=password',{method:'POST',headers,body:JSON.stringify({email,password})})
  const token=login.body?.access_token
  if(!login.response.ok||!token)throw Error('Real customer account could not authenticate')
  pass('real customer account authenticated')
  return{headers,auth:{...headers,Authorization:'Bearer '+token}}
}
async function main(){
  validateCustomerAndProofInputs()
  const cfg=await config(),session=await loginAccount(cfg,CUSTOMER_EMAIL,CUSTOMER_PASSWORD),auth=session.auth
  let ref=REFERENCE
  if(!ref){
    const functionName=PROVIDER==='paddle'?'paddle-checkout':'subscription-management'
    const body=PROVIDER==='paddle'
      ?{planCode:PLAN,billingCycle:BILLING,attribution:{source:ATTRIBUTION_SOURCE,medium:ATTRIBUTION_MEDIUM}}
      :{action:'createCheckout',planCode:PLAN,billingCycle:BILLING,currency:CURRENCY,attribution:{source:ATTRIBUTION_SOURCE,medium:ATTRIBUTION_MEDIUM}}
    const checkout=await jf(cfg.url+'/functions/v1/'+functionName,{method:'POST',headers:auth,body:JSON.stringify(body)})
    const url=checkout.body?.authorizationUrl||checkout.body?.checkoutUrl
    ref=checkout.body?.reference
    if(!checkout.response.ok||!ref||!url)throw Error(`Canonical ${PROVIDER} checkout did not initialize: ${JSON.stringify(checkout.body)}`)
    pass(`canonical ${PROVIDER} live checkout initialized for the confirmed customer`)
    console.log('PAYMENT PROVIDER: '+PROVIDER.toUpperCase())
    console.log('PAYMENT REFERENCE: '+ref)
    console.log('PAYMENT AUTHORIZATION URL: '+url)
    console.log('PAYMENT NEXT STEP: the customer must explicitly complete this live payment; then rerun with PRODUCTION_PAYMENT_REFERENCE='+ref)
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
  const status=await jf(cfg.url+'/functions/v1/subscription-management',{method:'POST',headers:auth,body:JSON.stringify({action:'status'})})
  if(!status.response.ok)throw Error('Could not read canonical subscription/payment status')
  const sub=status.body?.subscription
  const transactions=Array.isArray(status.body?.transactions)?status.body.transactions:[]
  const tx=transactions.find(x=>x.provider===PROVIDER&&(x.provider_reference===ref||x.metadata?.internal_reference===ref))
    ||transactions.find(x=>x.provider_reference===ref||x.metadata?.internal_reference===ref)
  if(!sub||sub.status!=='active')throw Error('Successful payment did not activate subscription')
  if(!tx||tx.status!=='success')throw Error('Successful payment did not settle payment ledger')
  if(tx.metadata?.test===true||tx.metadata?.test==='true'||tx.metadata?.test_reason||tx.metadata?.source==='production_e2e'){
    throw Error('Test/E2E payment metadata cannot satisfy real-customer production proof')
  }
  if(!tx.paid_at||!tx.verified_at)throw Error('Settled transaction is missing paid_at or verified_at timestamps')
  if(!(Number(tx.amount_cents)>0))throw Error('Settled transaction amount is missing or non-positive')
  if(String(tx.currency).toUpperCase()!==CURRENCY||tx.plan_code!==PLAN||tx.billing_cycle!==BILLING)throw Error('Settled transaction metadata mismatch')
  if(sub.business_id&&tx.business_id&&sub.business_id!==tx.business_id)throw Error('Subscription and payment ledger belong to different businesses')
  const attribution=tx.metadata?.attribution
  if(!attribution||attribution.source!==ATTRIBUTION_SOURCE||attribution.medium!==ATTRIBUTION_MEDIUM){
    throw Error('Actual customer acquisition attribution did not persist in the payment ledger')
  }
  if(verdict?.currency&&String(verdict.currency).toUpperCase()!==CURRENCY)throw Error('Provider verdict currency mismatch')
  pass(`${PROVIDER} live payment verified and Avenize ledger settled`)
  pass('subscription entitlement is active for the same business')
  pass('payment ledger contains paid_at, verified_at, positive amount, plan, currency, and billing cycle')
  pass('real acquisition source and medium persisted in the payment ledger')
  pass('provider + ledger + entitlement + attribution END-TO-END PRODUCTION PAYMENT PROOF COMPLETE')
}
main().catch(e=>{console.error('PAYMENT PROOF: FAIL — '+(e?.message||String(e)));process.exitCode=1})
