import { useState } from 'react'
import { Link } from 'react-router-dom'
import { AvenizeMark } from './AvenizeMark'
import { ArrowLeft, ArrowRight, Building2, Compass, KeyRound, UsersRound, type LucideIcon } from 'lucide-react'

type EntryPath = 'create' | 'join' | 'return' | 'explore'

type Props = {
  onCreateWorkspace: (context?: { teamSize?: string | null; firstWin?: string | null }) => void
}

/**
 * A guided front door for different reasons people arrive at Avenize.
 * It deliberately never assigns an application role: membership, invitation
 * acceptance and server-side authorization remain the source of truth.
 */
export default function SignupEntryChoice({ onCreateWorkspace }: Props) {
  const [path, setPath] = useState<EntryPath | null>(null)
  const [teamSize, setTeamSize] = useState('')
  const [firstWin, setFirstWin] = useState('')

  const choices: Array<{
    id: EntryPath
    icon: LucideIcon
    title: string
    description: string
  }> = [
    {
      id: 'create',
      icon: Building2,
      title: 'Set up a workspace',
      description: 'I’m starting a business workspace or setting up Avenize for my organization.',
    },
    {
      id: 'join',
      icon: UsersRound,
      title: 'Join my organization',
      description: 'My team already uses Avenize, or someone invited me to join.',
    },
    {
      id: 'return',
      icon: KeyRound,
      title: 'Continue to my workspace',
      description: 'I already have an Avenize account.',
    },
    {
      id: 'explore',
      icon: Compass,
      title: 'I’m still exploring',
      description: 'I want to understand Avenize before I decide how to use it.',
    },
  ]


  if (path === 'create') {
    const teamSizes = [
      { value: '1-5', label: '1–5 people' },
      { value: '6-15', label: '6–15 people' },
      { value: '16-30', label: '16–30 people' },
      { value: '31-75', label: '31–75 people' },
      { value: '76+', label: 'More than 75' },
    ]
    const firstWins = [
      { value: 'visibility', label: 'Understand how my business is doing' },
      { value: 'sales', label: 'Win and manage more customers' },
      { value: 'operations', label: 'Organize projects and daily work' },
      { value: 'finance', label: 'Track money, costs and cash flow' },
      { value: 'people', label: 'Bring my team and responsibilities together' },
    ]
    return <div className="min-h-screen bg-[var(--av-home-bg)] px-5 py-12 flex items-center justify-center">
      <section className="w-full max-w-2xl rounded-3xl border border-[var(--av-border)] bg-white p-7 sm:p-9 shadow-sm">
        <button type="button" aria-label="Back to choices" onClick={() => setPath(null)} className="mb-7 inline-flex min-h-11 items-center gap-2 text-sm text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">
          <ArrowLeft size={16} /> Back to choices
        </button>
        <div className="mb-5"><AvenizeMark size={42} aria-label="Avenize" className="text-[var(--av-primary)]" /></div>
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Set up your workspace</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight text-[var(--av-text)]">What would make Avenize useful first?</h1>
        <p className="mt-3 text-sm leading-6 text-[var(--av-text-secondary)]">A couple of optional choices help us point you to a useful first action. You can skip these and configure everything later.</p>
        <div className="mt-7 space-y-3">
          <h2 className="text-sm font-semibold text-[var(--av-text)]">How big is your team?</h2>
          <div className="flex flex-wrap gap-2">
            {teamSizes.map(option => <button key={option.value} type="button" aria-pressed={teamSize === option.value} onClick={() => setTeamSize(option.value)} className={teamSize === option.value ? 'min-h-10 rounded-full border border-[var(--av-primary)] bg-[var(--av-primary)] px-4 text-sm font-medium text-white' : 'min-h-10 rounded-full border border-[var(--av-border)] px-4 text-sm font-medium text-[var(--av-text-secondary)] hover:border-[var(--av-primary)]'}>{option.label}</button>)}
          </div>
        </div>
        <div className="mt-7 space-y-3">
          <h2 className="text-sm font-semibold text-[var(--av-text)]">What is your first priority?</h2>
          <div className="grid gap-2 sm:grid-cols-2">
            {firstWins.map(option => <button key={option.value} type="button" aria-pressed={firstWin === option.value} onClick={() => setFirstWin(option.value)} className={firstWin === option.value ? 'min-h-14 rounded-xl border border-[var(--av-primary)] bg-[var(--av-primary)]/5 px-4 py-3 text-left text-sm text-[var(--av-text)] ring-1 ring-[var(--av-primary)]' : 'min-h-14 rounded-xl border border-[var(--av-border)] px-4 py-3 text-left text-sm text-[var(--av-text-secondary)] hover:border-[var(--av-primary)]'}>{option.label}</button>)}
          </div>
        </div>
        <div className="mt-8 flex flex-col gap-3 sm:flex-row">
          <button type="button" aria-label="Continue to account setup" onClick={() => onCreateWorkspace({ teamSize: teamSize || null, firstWin: firstWin || null })} className="flex min-h-12 flex-1 items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 text-sm font-semibold text-white hover:opacity-90">Continue to account setup <ArrowRight size={16} /></button>
          <button type="button" onClick={() => onCreateWorkspace()} className="min-h-12 rounded-xl border border-[var(--av-border)] px-5 text-sm font-semibold text-[var(--av-text-secondary)] hover:bg-[var(--av-home-bg)]">Skip for now</button>
        </div>
      </section>
    </div>
  }

  if (path === 'return') {
    return <div className="min-h-screen bg-[var(--av-home-bg)] px-5 py-12 flex items-center justify-center">
      <section className="w-full max-w-lg rounded-3xl border border-[var(--av-border)] bg-white p-7 sm:p-9 shadow-sm">
        <button type="button" aria-label="Back to choices" onClick={() => setPath(null)} className="mb-7 inline-flex min-h-11 items-center gap-2 text-sm text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">
          <ArrowLeft size={16} /> Back to choices
        </button>
        <div className="mb-5"><AvenizeMark size={42} aria-label="Avenize" className="text-[var(--av-primary)]" /></div>
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Welcome back</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight text-[var(--av-text)]">Your work is waiting.</h1>
        <p className="mt-3 text-sm leading-6 text-[var(--av-text-secondary)]">Sign in and Avenize will open the workspace and tools your existing membership allows you to use.</p>
        <Link to="/login" aria-label="Sign in" className="mt-7 flex min-h-12 items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 text-sm font-semibold text-white hover:opacity-90">
          Sign in <ArrowRight size={16} />
        </Link>
      </section>
    </div>
  }

  if (path === 'join') {
    return <div className="min-h-screen bg-[var(--av-home-bg)] px-5 py-12 flex items-center justify-center">
      <section className="w-full max-w-lg rounded-3xl border border-[var(--av-border)] bg-white p-7 sm:p-9 shadow-sm">
        <button type="button" aria-label="Back to choices" onClick={() => setPath(null)} className="mb-7 inline-flex min-h-11 items-center gap-2 text-sm text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">
          <ArrowLeft size={16} /> Back to choices
        </button>
        <div className="mb-5"><AvenizeMark size={42} aria-label="Avenize" className="text-[var(--av-primary)]" /></div>
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Join your team</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight text-[var(--av-text)]">Your organization sets your access.</h1>
        <p className="mt-3 text-sm leading-6 text-[var(--av-text-secondary)]">Open the invitation link sent by your organization. It connects you to the right workspace and the role your administrator assigned—whether you work in finance, HR, sales, projects, operations or another team.</p>
        <div className="mt-5 rounded-2xl bg-[var(--av-home-bg)] p-4 text-sm leading-6 text-[var(--av-text-secondary)]">
          <strong className="text-[var(--av-text)]">Don’t have an invitation?</strong>
          <p>Ask your organization’s Avenize administrator to invite you. Choosing a role here never grants access by itself.</p>
        </div>
        <div className="mt-7 flex flex-col gap-3 sm:flex-row">
          <Link to="/login" className="flex min-h-12 flex-1 items-center justify-center rounded-xl border border-[var(--av-border)] px-4 text-sm font-semibold text-[var(--av-text)] hover:bg-[var(--av-home-bg)]">I already have an account</Link>
          <Link to="/" className="flex min-h-12 flex-1 items-center justify-center rounded-xl bg-[var(--av-primary)] px-4 text-sm font-semibold text-white hover:opacity-90">Back to Avenize</Link>
        </div>
      </section>
    </div>
  }

  if (path === 'explore') {
    return <div className="min-h-screen bg-[var(--av-home-bg)] px-5 py-12 flex items-center justify-center">
      <section className="w-full max-w-lg rounded-3xl border border-[var(--av-border)] bg-white p-7 sm:p-9 shadow-sm">
        <button type="button" aria-label="Back to choices" onClick={() => setPath(null)} className="mb-7 inline-flex min-h-11 items-center gap-2 text-sm text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">
          <ArrowLeft size={16} /> Back to choices
        </button>
        <div className="mb-5"><AvenizeMark size={42} aria-label="Avenize" className="text-[var(--av-primary)]" /></div>
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Find your starting point</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight text-[var(--av-text)]">Start with the work you need to do.</h1>
        <p className="mt-3 text-sm leading-6 text-[var(--av-text-secondary)]">Avenize brings people, customers, projects and money into one connected workspace. If your organization already uses Avenize, join through its invitation. If you’re setting up a new workspace, we’ll guide you through a few short questions.</p>
        <div className="mt-7 grid gap-3 sm:grid-cols-2">
          <button type="button" aria-label="Set up a workspace" onClick={() => setPath('create')} className="flex min-h-12 items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 text-sm font-semibold text-white hover:opacity-90">Set up a workspace <ArrowRight size={16} /></button>
          <button type="button" onClick={() => setPath('join')} className="flex min-h-12 items-center justify-center gap-2 rounded-xl border border-[var(--av-border)] px-4 text-sm font-semibold text-[var(--av-text)] hover:bg-[var(--av-home-bg)]">Join an organization</button>
        </div>
      </section>
    </div>
  }

  return <main className="min-h-screen bg-[var(--av-home-bg)] px-4 py-10 sm:px-6 sm:py-14">
    <div className="mx-auto max-w-5xl">
      <header className="mb-10 flex items-center justify-between gap-4">
        <Link to="/" aria-label="Avenize home" className="inline-flex items-center gap-3 text-[var(--av-text)]">
          <AvenizeMark size={40} className="text-[var(--av-primary)]" />
          <span className="text-xl font-semibold tracking-tight">Avenize</span>
        </Link>
        <Link to="/login" className="rounded-lg px-3 py-2 text-sm font-medium text-[var(--av-text-secondary)] hover:bg-white">Already have an account? <span className="text-[var(--av-primary)]">Sign in</span></Link>
      </header>
      <div className="mx-auto max-w-2xl text-center">
        <p className="text-xs font-semibold uppercase tracking-[0.18em] text-[var(--av-primary)]">A better starting point</p>
        <h1 className="mt-3 text-3xl font-semibold tracking-tight text-[var(--av-text)] sm:text-4xl">What brings you to Avenize?</h1>
        <p className="mx-auto mt-4 max-w-xl text-base leading-7 text-[var(--av-text-secondary)]">Choose the path that fits you. We’ll guide your next step, then shape your workspace around your responsibilities.</p>
      </div>
      <div className="mt-9 grid gap-4 sm:grid-cols-2">
        {choices.map((choice, index) => {
          const Icon = choice.icon
          return <button key={choice.id} type="button" aria-label={choice.title} onClick={() => setPath(choice.id)} className="group relative flex min-h-40 items-start gap-4 rounded-2xl border border-[var(--av-border)] bg-white p-5 text-left shadow-sm transition hover:-translate-y-0.5 hover:border-[var(--av-primary)]/50 hover:shadow-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2">
            <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-[var(--av-home-bg)] text-[var(--av-primary)]"><Icon size={23} strokeWidth={1.8} /></span>
            <span className="min-w-0 flex-1">
              <span className="block text-xs font-semibold tracking-[0.14em] text-[var(--av-text-secondary)]">0{index + 1}</span>
              <span className="mt-2 block text-lg font-semibold text-[var(--av-text)]">{choice.title}</span>
              <span className="mt-2 block text-sm leading-6 text-[var(--av-text-secondary)]">{choice.description}</span>
            </span>
            <ArrowRight className="mt-1 shrink-0 text-[var(--av-text-secondary)] transition group-hover:translate-x-1 group-hover:text-[var(--av-primary)]" size={18} />
          </button>
        })}
      </div>
      <p className="mt-8 text-center text-xs leading-5 text-[var(--av-text-secondary)]">Your choice guides the experience. Your organization’s membership and permissions always determine what you can access.</p>
    </div>
  </main>
}
