import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { useNavigate } from 'react-router-dom'
import { ArrowRight, BriefcaseBusiness, Check, ChevronLeft, ChevronRight, Users, X } from 'lucide-react'

const PEOPLE = [
  {
    src: 'https://images.pexels.com/photos/30690402/pexels-photo-30690402.jpeg?auto=compress&cs=tinysrgb&w=1400',
    alt: 'African businesswomen collaborating in a Lagos office',
    label: 'Leadership',
    note: 'Make decisions with the business context around them.',
  },
  {
    src: 'https://images.pexels.com/photos/30677714/pexels-photo-30677714.jpeg?auto=compress&cs=tinysrgb&w=1400',
    alt: 'African professionals collaborating in a Lagos office',
    label: 'Teams',
    note: 'Keep work, conversations and responsibility connected.',
  },
  {
    src: 'https://images.pexels.com/photos/34707245/pexels-photo-34707245.jpeg?auto=compress&cs=tinysrgb&w=1400',
    alt: 'African woman entrepreneur working in a modern Lagos office',
    label: 'Builders',
    note: 'Spend less time stitching systems together and more time running the business.',
  },
]

const STEPS = [
  {
    eyebrow: 'First, your business',
    title: 'What kind of business are you running?',
    options: [
      ['services', 'Services & consulting'],
      ['construction', 'Construction & field work'],
      ['real_estate', 'Real estate & property'],
      ['retail', 'Retail & commerce'],
      ['manufacturing', 'Manufacturing'],
      ['other', 'Something else'],
    ],
  },
  {
    eyebrow: 'Then, your team',
    title: 'How many people need to work in Avenize?',
    options: [
      ['1-5', '1–5 people'],
      ['6-15', '6–15 people'],
      ['16-30', '16–30 people'],
      ['31-75', '31–75 people'],
      ['76+', '76+ people'],
    ],
  },
  {
    eyebrow: 'Finally, your first win',
    title: 'What should feel under control first?',
    options: [
      ['visibility', 'Know what is happening'],
      ['sales', 'Capture and convert demand'],
      ['operations', 'Keep work moving'],
      ['finance', 'See money clearly'],
      ['people', 'Organize the team'],
    ],
  },
] as const

function isMarketingSurface() {
  if (typeof window === 'undefined') return false
  return window.location.pathname === '/' && window.location.hostname !== 'app.avenize.com'
}

function PeopleSection() {
  return (
    <section id="people" className="px-4 py-20 sm:px-6 sm:py-24" style={{ background: '#111827' }}>
      <style>{`
        @keyframes avenizePeopleFloat { 0%, 100% { transform: translateY(0); } 50% { transform: translateY(-6px); } }
        @media (prefers-reduced-motion: no-preference) {
          .avenize-people-card:nth-child(2) { animation: avenizePeopleFloat 7s ease-in-out infinite; }
          .avenize-people-card:nth-child(3) { animation: avenizePeopleFloat 8.5s ease-in-out infinite reverse; }
        }
      `}</style>
      <div className="mx-auto max-w-7xl">
        <div className="grid items-end gap-8 lg:grid-cols-[.9fr_1.1fr] lg:gap-16">
          <div>
            <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/8 px-3 py-1.5 text-xs font-semibold uppercase tracking-[0.16em] text-white/75">
              <Users size={14} /> Real people. Real work.
            </div>
            <h2 className="max-w-xl text-4xl font-bold tracking-tight text-white sm:text-5xl">
              Avenize is built around the people who actually run the business.
            </h2>
            <p className="mt-5 max-w-xl text-lg leading-relaxed text-white/65">
              A founder needs clarity. A finance lead needs control. A team needs the next action. Avenize gives each person the same business, in a form they can use.
            </p>
            <p className="mt-4 text-sm text-white/45">Photography is illustrative and does not represent Avenize customers or endorsements.</p>
          </div>
          <div className="grid gap-4 sm:grid-cols-3">
            {PEOPLE.map((person, index) => (
              <article key={person.src} className={`avenize-people-card group overflow-hidden rounded-[1.75rem] border border-white/10 bg-white/5 ${index === 0 ? 'sm:-translate-y-6' : ''}`}>
                <div className="aspect-[4/5] overflow-hidden bg-white/5">
                  <img
                    src={person.src}
                    alt={person.alt}
                    loading="lazy"
                    decoding="async"
                    className="h-full w-full object-cover transition duration-700 group-hover:scale-[1.035]"
                  />
                </div>
                <div className="p-4 sm:p-5">
                  <p className="text-sm font-semibold text-white">{person.label}</p>
                  <p className="mt-1 text-xs leading-relaxed text-white/55">{person.note}</p>
                </div>
              </article>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}

function QuickStartModal({ onClose }: { onClose: () => void }) {
  const navigate = useNavigate()
  const [step, setStep] = useState(0)
  const [answers, setAnswers] = useState<Record<string, string>>({})

  const current = STEPS[step]
  const selected = answers[step]

  const choose = (value: string) => setAnswers((prev) => ({ ...prev, [step]: value }))

  const finish = () => {
    const payload = {
      industry: answers[0] ?? null,
      teamSize: answers[1] ?? null,
      firstWin: answers[2] ?? null,
      capturedAt: new Date().toISOString(),
    }
    localStorage.setItem('avenize_pre_signup', JSON.stringify(payload))
    navigate('/signup?from=marketing-onboarding')
    onClose()
  }

  return (
    <div className="fixed inset-0 z-[100] flex items-center justify-center bg-black/60 px-4 py-6 backdrop-blur-sm" role="dialog" aria-modal="true" aria-labelledby="avenize-start-title">
      <div className="relative max-h-[92vh] w-full max-w-2xl overflow-auto rounded-[2rem] bg-white shadow-2xl">
        <button onClick={onClose} aria-label="Close" className="absolute right-4 top-4 rounded-full p-2 text-slate-500 transition hover:bg-slate-100 hover:text-slate-900"><X size={20} /></button>
        <div className="p-6 sm:p-9">
          <div className="mb-8 flex items-center gap-2" aria-label={`Step ${step + 1} of ${STEPS.length}`}>
            {STEPS.map((_, index) => <div key={index} className={`h-1.5 flex-1 rounded-full transition ${index <= step ? 'bg-[#155BB4]' : 'bg-slate-200'}`} />)}
          </div>
          <div className="mb-7 max-w-xl">
            <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[#155BB4]">{current.eyebrow}</p>
            <h2 id="avenize-start-title" className="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl">{current.title}</h2>
            <p className="mt-3 text-sm leading-relaxed text-slate-500">Avenize will use this to shape your starting point. No account is created yet.</p>
          </div>
          <div className="grid gap-3 sm:grid-cols-2">
            {current.options.map(([value, label]) => (
              <button
                key={value}
                type="button"
                onClick={() => choose(value)}
                className={`flex min-h-14 items-center justify-between rounded-2xl border px-4 py-3 text-left text-sm font-semibold transition ${selected === value ? 'border-[#155BB4] bg-[#155BB4]/[0.06] text-slate-950 shadow-sm' : 'border-slate-200 bg-white text-slate-700 hover:border-slate-300 hover:bg-slate-50'}`}
              >
                <span>{label}</span>
                {selected === value && <Check size={18} className="shrink-0 text-[#155BB4]" />}
              </button>
            ))}
          </div>
          <div className="mt-8 flex flex-col-reverse gap-3 sm:flex-row sm:items-center sm:justify-between">
            <button type="button" onClick={step === 0 ? onClose : () => setStep((value) => value - 1)} className="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-200 px-4 py-3 text-sm font-semibold text-slate-700 transition hover:bg-slate-50">
              <ChevronLeft size={17} /> {step === 0 ? 'Back to page' : 'Back'}
            </button>
            {!selected ? (
              <button type="button" onClick={finish} className="rounded-xl px-5 py-3 text-sm font-semibold text-slate-500 transition hover:bg-slate-50 sm:ml-auto">Skip and continue to signup</button>
            ) : step === STEPS.length - 1 ? (
              <button type="button" onClick={finish} className="inline-flex items-center justify-center gap-2 rounded-xl bg-[#155BB4] px-5 py-3 text-sm font-semibold text-white transition hover:-translate-y-0.5 hover:shadow-lg sm:ml-auto">Continue to free setup <ArrowRight size={17} /></button>
            ) : (
              <button type="button" onClick={() => setStep((value) => value + 1)} className="inline-flex items-center justify-center gap-2 rounded-xl bg-[#155BB4] px-5 py-3 text-sm font-semibold text-white transition hover:-translate-y-0.5 hover:shadow-lg sm:ml-auto">Next <ChevronRight size={17} /></button>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}

export default function MarketingLaunchBridge() {
  const [mount, setMount] = useState<HTMLElement | null>(null)
  const [open, setOpen] = useState(false)

  useEffect(() => {
    if (!isMarketingSurface()) return
    const main = document.querySelector('main')
    if (!main) return
    const hero = main.firstElementChild
    if (!hero) return
    const container = document.createElement('div')
    container.id = 'avenize-marketing-people-mount'
    main.insertBefore(container, hero.nextSibling)
    setMount(container)
    return () => container.remove()
  }, [])

  useEffect(() => {
    if (!isMarketingSurface()) return
    const onClick = (event: MouseEvent) => {
      if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
      const target = event.target
      if (!(target instanceof Element)) return
      const anchor = target.closest('a[href]')
      if (!(anchor instanceof HTMLAnchorElement)) return
      const url = new URL(anchor.href, window.location.origin)
      if (url.origin !== window.location.origin || url.pathname !== '/signup') return
      event.preventDefault()
      setOpen(true)
    }
    document.addEventListener('click', onClick)
    return () => document.removeEventListener('click', onClick)
  }, [])

  if (!mount) return null
  return createPortal(
    <>
      <PeopleSection />
      {open && <QuickStartModal onClose={() => setOpen(false)} />}
    </>,
    mount,
  )
}
