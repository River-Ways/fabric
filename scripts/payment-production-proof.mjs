#!/usr/bin/env node
import { spawn } from 'node:child_process'
// Provider-neutral production payment certification.
// NGN is certified through Paystack; USD is certified through Paddle.
// The script never fabricates success: provider verification + Avenize ledger + entitlement must all settle.

const SUPABASE_URL=(process.env.SUPABASE_URL||'').replace(/\/$/,'')
const SUPABASE_KEY=process.env.SUPABASE_KEY||process.env.SUPABASE_ANON_KEY||''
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
async function verifyAccountingProof(reference) {
  if (!/^[a-zA-Z0-9_-]{5,200}$/.test(reference)) {
    throw Error('Provider reference must be a bounded canonical identifier')
  }
  const host=process.env.ADS_PRODUCTION_PGHOST
  const user=process.env.ADS_PRODUCTION_PGUSER
  const password=process.env.ADS_PRODUCTION_PGPASSWORD
  const database=process.env.ADS_PRODUCTION_PGDATABASE
  if (!host || !user || !password || !database ||
      !(host.endsWith('.supabase.co') || host.endsWith('.pooler.supabase.com'))) {
    throw Error('Independent read-only production accounting evidence is not configured')
  }
  const result=await new Promise((resolve)=>{
    const child=spawn('psql',[
      '-X','-At','-F',',','-v','ON_ERROR_STOP=1',
      '-v','provider='+PROVIDER,'-v','reference='+reference,
      '-v','currency='+CURRENCY,'-v','plan='+PLAN,
      '-v','billing='+BILLING,'-f','tests/database/44_ads_payment_reference_proof.sql',
    ],{
      timeout:15000,
      env:{...process.env,PGHOST:host,PGUSER:user,PGPASSWORD:password,
        PGDATABASE:database,PGPORT:process.env.ADS_PRODUCTION_PGPORT||'5432',
        PGOPTIONS:'-c default_transaction_read_only=on -c statement_timeout=10000'},
    })
    let output=''
    child.stdout.on('data',(part)=>{output+=part.toString()})
    child.on('error',()=>resolve({code:127,output:''}))
    child.on('close',(code)=>resolve({code:code??1,output}))
  })
  const rows=result.output.trim().split(/\r?\n/).filter(Boolean)
  const evidence=rows.length===1?rows[0].split(','):[]
  if(result.code!==0||evidence.length!==11||evidence.some(v=>v!=='t')) {
    throw Error('Provider ledger, single receipt, accounting and entitlement did not reconcile')
  }
  pass('read-only production DB confirms exactly one settled receipt and accounting row')
}

async function main(){
  const cfg=await config(),headers={apikey:cfg.key,'Content-Type':'application/json'}
  if(INIT_ONLY&&REFERENCE)throw Error('PRODUCTION_E2E_INIT_ONLY and PRODUCTION_E2E_REFERENCE cannot be used together')
  // Never create/delete production users during certification. Require an
  // existing dedicated QA account with a real, approved business membership.
  const email=process.env.E2E_EMAIL||''
  const password=process.env.E2E_PASSWORD||''
  if(!email||!password)throw Error('Use a pre-existing E2E_EMAIL/E2E_PASSWORD test account with active business membership')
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
    if(verdict?.providerMode!=='live')throw Error('Live provider billing credentials must be used; sandbox/test payments cannot certify ads')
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
    await verifyAccountingProof(ref)
    pass('provider + ledger + receipt + accounting + entitlement END-TO-END CONVERSION PROOF COMPLETE')
  } finally {
    // Certification never modifies or deletes the QA account.
  }
}
main().catch(e=>{console.error('PAYMENT PROOF: FAIL — '+(e?.message||String(e)));process.exitCode=1})
