import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { ShieldCheck, ShieldAlert, LoaderCircle } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { getRiverwaysAdminAccessStatus } from '../lib/riverwaysAdmin'
type Stage = 'loading' | 'enroll' | 'challenge' | 'denied' | 'error'
export default function RiverwaysAdminMfa() {
  const navigate=useNavigate()
  const [stage,setStage]=useState<Stage>('loading')
  const [factorId,setFactorId]=useState('')
  const [challengeId,setChallengeId]=useState('')
  const [qrCode,setQrCode]=useState('')
  const [secret,setSecret]=useState('')
  const [code,setCode]=useState('')
  const [busy,setBusy]=useState(false)
  const [error,setError]=useState('')
  useEffect(()=>{
    let active=true
    const prepare=async()=>{
      try{
        const access=await getRiverwaysAdminAccessStatus()
        if(!active)return
        if(!access.is_admin_member||!access.mfa_required){setStage('denied');return}
        if(access.aal==='aal2'){navigate('/riverways-admin',{replace:true});return}
        const {data:factorData,error:listError}=await supabase.auth.mfa.listFactors()
        if(listError)throw listError
        const factors=factorData?.totp??[]
        const verified=factors.find(f=>f.status==='verified')
        if(verified){
          const {data:challenge,error:challengeError}=await supabase.auth.mfa.challenge({factorId:verified.id})
          if(challengeError)throw challengeError
          if(!active)return
          setFactorId(verified.id);setChallengeId(challenge.id);setStage('challenge');return
        }
        for(const pending of factors.filter(f=>f.status!=='verified')){
          const {error:removeError}=await supabase.auth.mfa.unenroll({factorId:pending.id})
          if(removeError)throw removeError
        }
        const {data:enrolled,error:enrollError}=await supabase.auth.mfa.enroll({factorType:'totp',friendlyName:'Avenize River Ways Admin'})
        if(enrollError)throw enrollError
        if(!enrolled?.totp?.qr_code||!enrolled.totp.secret)throw new Error('Authenticator setup did not return a QR code and secret.')
        const {data:challenge,error:challengeError}=await supabase.auth.mfa.challenge({factorId:enrolled.id})
        if(challengeError)throw challengeError
        if(!active)return
        setFactorId(enrolled.id);setChallengeId(challenge.id);setQrCode(enrolled.totp.qr_code);setSecret(enrolled.totp.secret);setStage('enroll')
      }catch(cause){if(active){setError(cause instanceof Error?cause.message:'Unable to prepare platform-admin MFA.');setStage('error')}}
    }
    void prepare()
    return()=>{active=false}
  },[navigate])
  const verify=async()=>{
    if(!factorId||!challengeId||code.length!==6)return
    setBusy(true);setError('')
    try{
      const {error:verifyError}=await supabase.auth.mfa.verify({factorId,challengeId,code})
      if(verifyError)throw verifyError
      const access=await getRiverwaysAdminAccessStatus()
      if(access.aal!=='aal2')throw new Error('Authenticator verified, but the session has not reached the required security level. Sign out and sign in again, then retry.')
      navigate('/riverways-admin',{replace:true})
    }catch(cause){setError(cause instanceof Error?cause.message:'The authenticator code could not be verified.')}
    finally{setBusy(false)}
  }
  if(stage==='loading')return <main className="grid min-h-screen place-items-center bg-slate-950 text-white"><LoaderCircle className="animate-spin" size={28}/></main>
  if(stage==='denied')return <main className="grid min-h-screen place-items-center bg-slate-950 px-6 text-white"><section className="max-w-md rounded-2xl border border-white/10 bg-slate-900 p-8 text-center"><ShieldAlert className="mx-auto mb-4 text-amber-400" size={36}/><h1 className="text-xl font-semibold">Access restricted</h1><p className="mt-3 text-sm text-slate-400">This setup is available only to an authorized River Ways platform administrator.</p></section></main>
  return <main className="grid min-h-screen place-items-center bg-slate-950 px-6 py-10 text-white"><section className="w-full max-w-lg rounded-2xl border border-white/10 bg-slate-900 p-7 shadow-2xl">
    <ShieldCheck className="mb-4 text-emerald-400" size={36}/><p className="text-xs font-semibold uppercase tracking-[0.18em] text-emerald-300">River Ways · Platform security</p>
    <h1 className="mt-2 text-2xl font-semibold">Verify your authenticator</h1>
    <p className="mt-3 text-sm leading-6 text-slate-400">A server-verified authenticator is required before the River Ways control plane can open. This is separate from business-level MFA.</p>
    {stage==='enroll'&&<div className="mt-6 space-y-4"><p className="text-sm text-slate-300">Scan this QR code with your authenticator app. If scanning is unavailable, enter the setup key manually.</p><div className="mx-auto flex w-fit rounded-xl bg-white p-3"><img src={qrCode} alt="River Ways admin authenticator QR code" className="h-48 w-48"/></div><div><p className="text-xs text-slate-500">Manual setup key</p><code className="mt-1 block break-all rounded-lg bg-slate-950 p-3 text-sm text-emerald-200">{secret}</code></div></div>}
    {stage==='challenge'&&<p className="mt-6 text-sm text-slate-300">Enter the current six-digit code from your registered authenticator app.</p>}
    {error&&<p role="alert" className="mt-4 text-sm text-rose-300">{error}</p>}
    {stage==='error'&&<button type="button" onClick={()=>window.location.reload()} className="mt-4 w-full rounded-xl border border-white/10 px-4 py-3 text-sm text-slate-300 hover:bg-white/5">Retry setup</button>}
    <form className="mt-6 space-y-4" onSubmit={event=>{event.preventDefault();void verify()}}>
      <label className="block text-sm text-slate-300" htmlFor="riverways-admin-totp">Authenticator code</label>
      <input id="riverways-admin-totp" value={code} onChange={event=>setCode(event.target.value.replace(/\D/g,'').slice(0,6))} inputMode="numeric" autoComplete="one-time-code" maxLength={6} className="w-full rounded-xl border border-white/10 bg-slate-950 px-4 py-3 text-center font-mono text-xl tracking-[0.35em] text-white outline-none focus:border-emerald-500" placeholder="000000"/>
      <button type="submit" disabled={busy||code.length!==6||!factorId||!challengeId} className="flex w-full items-center justify-center gap-2 rounded-xl bg-emerald-600 px-4 py-3 text-sm font-semibold text-white disabled:cursor-not-allowed disabled:opacity-50">{busy&&<LoaderCircle className="animate-spin" size={16} />}{busy?'Verifying…':'Verify and open control plane'}</button>
    </form><button type="button" onClick={()=>navigate('/login')} className="mt-4 w-full text-sm text-slate-500 hover:text-slate-300">Return to sign in</button>
  </section></main>
}
