import { useEffect, useRef, useState, type KeyboardEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { ArrowLeft, ArrowRight, Check, X } from 'lucide-react'
import { trackPreSignupComplete, trackStartOnboarding } from '../lib/metaPixel'

type Props = { open: boolean; onClose: () => void }

const industries = [
  { value: 'services', label: 'Services & consulting', description: 'Professional services, agencies and client work' },
  { value: 'retail', label: 'Retail & commerce', description: 'Shops, distribution and online sales' },
  { value: 'construction', label: 'Construction & property', description: 'Projects, sites and property operations' },
  { value: 'manufacturing', label: 'Manufacturing', description: 'Production, inventory and delivery' },
  { value: 'other', label: 'Something else', description: 'Another kind of business' },
]

const teamSizes = [
  { value: '1-5', label: '1–5 people' },
  { value: '6-15', label: '6–15 people' },
  { value: '16-30', label: '16–30 people' },
  { value: '31-75', label: '31–75 people' },
  { value: '76+', label: '76+ people' },
]

const firstWins = [
  { value: 'visibility', label: 'Know what is happening', description: 'Get a clear view of the whole business' },
  { value: 'sales', label: 'Capture and convert demand', description: 'Keep leads, customers and follow-ups connected' },
  { value: 'operations', label: 'Keep work moving', description: 'Make ownership, tasks and delivery visible' },
  { value: 'finance', label: 'See money clearly', description: 'Understand cash, costs and commitments' },
]

export default function PreSignupFlow({ open, onClose }: Props) {
  const navigate = useNavigate()
  const dialogRef = useRef<HTMLDivElement>(null)
  const firstOptionRef = useRef<HTMLButtonElement>(null)
  const [step, setStep] = useState(0)
  const [industry, setIndustry] = useState('services')
  const [teamSize, setTeamSize] = useState('1-5')
  const [firstWin, setFirstWin] = useState('visibility')

  const returnFocusRef = useRef<HTMLElement | null>(null)

  useEffect(() => {
    if (!open) return
    const activeElement = document.activeElement
    returnFocusRef.current = activeElement instanceof HTMLElement && activeElement !== document.body
      ? activeElement
      : null
    setStep(0)
    trackStartOnboarding()
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.body.style.overflow = previousOverflow
      const target = returnFocusRef.current
      returnFocusRef.current = null
      if (target?.isConnected) {
        requestAnimationFrame(() => {
          if (target.isConnected) target.focus()
        })
      }
    }
  }, [open])

  // Each step replaces the option group. Move focus into the new group so
  // keyboard and screen-reader users never land on the document body.
  useEffect(() => {
    if (!open) return
    const focusFrame = requestAnimationFrame(() => firstOptionRef.current?.focus())
    return () => cancelAnimationFrame(focusFrame)
  }, [open, step])

  const complete = () => {
    const context = { industry, teamSize, firstWin, capturedAt: new Date().toISOString() }
    try { window.localStorage.setItem('avenize_pre_signup', JSON.stringify(context)) } catch { /* Signup remains available if storage is disabled. */ }
    trackPreSignupComplete(industry, teamSize, firstWin)
    onClose()
    navigate('/signup?from=marketing-onboarding')
  }

  const handleKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.key === 'Escape') {
      event.preventDefault()
      onClose()
      return
    }
    if (event.key !== 'Tab') return
    const nodes = dialogRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), a[href], [tabindex]:not([tabindex="-1"])')
    if (!nodes?.length) return
    const first = nodes[0]
    const last = nodes[nodes.length - 1]
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault()
      last.focus()
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault()
      first.focus()
    }
  }

  if (!open) return null

  const title = step === 0
    ? 'What kind of business are you running?'
    : step === 1
      ? 'How big is your team?'
      : 'What would make the biggest difference first?'

  return (
    <div className="fixed inset-0 z-[100] grid place-items-center overflow-y-auto bg-[rgba(17,20,16,.66)] p-3 backdrop-blur-sm sm:p-6" onMouseDown={(event) => { if (event.target === event.currentTarget) onClose() }}>
      <div ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby="avenize-pre-signup-title" aria-describedby="avenize-pre-signup-description" onKeyDown={handleKeyDown} className="relative my-auto w-full max-w-xl overflow-hidden rounded-[1.75rem] border border-black/10 bg-[var(--av-brand-porcelain,#F5F5F0)] shadow-2xl">
        <div className="flex items-center justify-between border-b border-black/10 px-5 py-4 sm:px-7">
          <div className="flex items-center gap-2 text-xs font-semibold tracking-[.16em] text-[var(--av-brand-sage,#74796F)]">
            <span className="h-2 w-2 rounded-full bg-[var(--av-brand-lime,#D8F45B)]" />
            A QUICK START
          </div>
          <div className="flex items-center gap-3">
            <span className="text-xs tabular-nums text-[var(--av-brand-sage,#74796F)]">0{step + 1} / 03</span>
            <button type="button" onClick={onClose} aria-label="Close onboarding" className="grid h-9 w-9 place-items-center rounded-full text-[var(--av-brand-obsidian,#111410)] transition hover:bg-black/5 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-obsidian,#111410)]"><X size={18} /></button>
          </div>
        </div>

        <div className="px-5 pb-6 pt-6 sm:px-7 sm:pb-7 sm:pt-8">
          <div
            role="progressbar"
            aria-label="Onboarding progress"
            aria-valuemin={1}
            aria-valuemax={3}
            aria-valuenow={step + 1}
            aria-valuetext={`Step ${step + 1} of 3`}
            className="mb-6 flex gap-1.5"
          >
            {[0, 1, 2].map((item) => <span key={item} className={`h-1.5 flex-1 rounded-full ${item <= step ? 'bg-[var(--av-brand-obsidian,#111410)]' : 'bg-black/10'}`} />)}
          </div>
          <h2 id="avenize-pre-signup-title" className="max-w-lg text-2xl font-semibold tracking-tight text-[var(--av-brand-obsidian,#111410)] sm:text-3xl">{title}</h2>
          <p id="avenize-pre-signup-description" className="mt-2 max-w-lg text-sm leading-6 text-[var(--av-brand-sage,#74796F)]">
            {step === 0 ? 'We will shape your starting point around the way your business works.' : step === 1 ? 'This helps us keep the first setup useful without adding unnecessary steps.' : 'Choose the first outcome you want Avenize to make clearer.'}
          </p>

          {step === 0 && (
            <div className="mt-6 grid gap-2 sm:grid-cols-2">
              {industries.map((item, index) => <button key={item.value} ref={index === 0 ? firstOptionRef : undefined} type="button" aria-pressed={industry === item.value} onClick={() => setIndustry(item.value)} className={`group flex min-h-[76px] items-start gap-3 rounded-xl border p-4 text-left transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-obsidian,#111410)] ${industry === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-white shadow-sm' : 'border-black/10 bg-white/60 hover:bg-white'}`}>
                <span className={`mt-0.5 grid h-5 w-5 shrink-0 place-items-center rounded-full border ${industry === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-[var(--av-brand-obsidian,#111410)] text-white' : 'border-black/20 text-transparent'}`}><Check size={12} /></span>
                <span><strong className="block text-sm font-semibold text-[var(--av-brand-obsidian,#111410)]">{item.label}</strong><small className="mt-1 block text-xs leading-5 text-[var(--av-brand-sage,#74796F)]">{item.description}</small></span>
              </button>)}
            </div>
          )}

          {step === 1 && (
            <div className="mt-6 grid gap-2 sm:grid-cols-2">
              {teamSizes.map((item, index) => <button key={item.value} ref={index === 0 ? firstOptionRef : undefined} type="button" aria-pressed={teamSize === item.value} onClick={() => setTeamSize(item.value)} className={`flex min-h-14 items-center justify-between rounded-xl border px-4 text-left text-sm font-semibold transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-obsidian,#111410)] ${teamSize === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-white text-[var(--av-brand-obsidian,#111410)] shadow-sm' : 'border-black/10 bg-white/60 text-[var(--av-brand-sage,#74796F)] hover:bg-white'}`}>
                {item.label}<span className={`grid h-5 w-5 place-items-center rounded-full border ${teamSize === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-[var(--av-brand-obsidian,#111410)] text-white' : 'border-black/20 text-transparent'}`}><Check size={12} /></span>
              </button>)}
            </div>
          )}

          {step === 2 && (
            <div className="mt-6 grid gap-2">
              {firstWins.map((item, index) => <button key={item.value} ref={index === 0 ? firstOptionRef : undefined} type="button" aria-pressed={firstWin === item.value} onClick={() => setFirstWin(item.value)} className={`flex min-h-[72px] items-start justify-between gap-3 rounded-xl border p-4 text-left transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-obsidian,#111410)] ${firstWin === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-white shadow-sm' : 'border-black/10 bg-white/60 hover:bg-white'}`}>
                <span><strong className="block text-sm font-semibold text-[var(--av-brand-obsidian,#111410)]">{item.label}</strong><small className="mt-1 block text-xs leading-5 text-[var(--av-brand-sage,#74796F)]">{item.description}</small></span>
                <span className={`mt-0.5 grid h-5 w-5 shrink-0 place-items-center rounded-full border ${firstWin === item.value ? 'border-[var(--av-brand-obsidian,#111410)] bg-[var(--av-brand-obsidian,#111410)] text-white' : 'border-black/20 text-transparent'}`}><Check size={12} /></span>
              </button>)}
            </div>
          )}

          <div className="mt-7 flex items-center justify-between gap-3 border-t border-black/10 pt-5">
            {step > 0 ? <button type="button" onClick={() => setStep(value => value - 1)} className="inline-flex min-h-11 items-center gap-2 rounded-xl px-3 text-sm font-semibold text-[var(--av-brand-sage,#74796F)] transition hover:bg-black/5"><ArrowLeft size={16} /> Back</button> : <span className="text-xs text-[var(--av-brand-sage,#74796F)]">Takes less than a minute</span>}
            <button type="button" onClick={() => step < 2 ? setStep(value => value + 1) : complete()} className="inline-flex min-h-12 items-center justify-center gap-2 rounded-xl bg-[var(--av-brand-obsidian,#111410)] px-5 text-sm font-semibold text-white transition hover:bg-[var(--av-brand-graphite,#242820)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-brand-obsidian,#111410)]">
              {step < 2 ? <>Next <ArrowRight size={16} /></> : <>Continue to free setup <ArrowRight size={16} /></>}
            </button>
          </div>
        </div>
      </div>
    </div>
  )
}
