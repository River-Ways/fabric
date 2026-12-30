import type { ReactNode } from 'react'
import {
  Activity, ArrowUpRight, BookOpen, Boxes, ClipboardCheck,
  Hammer, Layers3, ShieldCheck, TestTube2, Wrench,
} from 'lucide-react'

const ROOT = 'https://github.com/River-Ways/fabric'
const BRANCH = 'foundry/standing-engineering-system-20261230-r3'
const DOC = (path: string) => `${ROOT}/blob/${BRANCH}/${path}`

const WORK_AREAS = [
  {
    title: 'Architecture Studio',
    icon: Layers3,
    description: 'Map the user outcome, affected modules, contracts, data boundaries, dependencies and recovery path before construction.',
    output: 'Reviewed design and impact map',
  },
  {
    title: 'Construction Yard',
    icon: Hammer,
    description: 'Build one scoped feature or upgrade on an isolated branch. Preserve unrelated branches and the working application.',
    output: 'Small, reviewable implementation branch',
  },
  {
    title: 'Testing Laboratory',
    icon: TestTube2,
    description: 'Run risk-selected unit, contract, database, authorization, browser, accessibility and regression tests against synthetic data.',
    output: 'Reproducible exact-commit test evidence',
  },
  {
    title: 'Integration Workshop',
    icon: Boxes,
    description: 'Check module, route, RPC, schema, event, entitlement and provider compatibility before accepting a change.',
    output: 'Cross-module integration evidence',
  },
  {
    title: 'Certification & Release',
    icon: ShieldCheck,
    description: 'Review independent evidence, operational readiness, rollback or forward recovery, and separate production authorization.',
    output: 'Release decision tied to an exact SHA',
  },
  {
    title: 'Monitoring & Improvement',
    icon: Activity,
    description: 'Observe post-release health, customer impact, regressions and opportunities to improve existing capabilities.',
    output: 'Monitoring record and next improvement',
  },
]

const LIFECYCLE = [
  'PROPOSED', 'DESIGNED', 'CONSTRUCTING', 'IMPLEMENTED', 'TESTED',
  'INDEPENDENTLY VALIDATED', 'INTEGRATED', 'CERTIFIED', 'RELEASED', 'MONITORED',
]

function ResourceLink({ href, children }: { href: string; children: ReactNode }) {
  return (
    <a href={href} target="_blank" rel="noreferrer"
      className="inline-flex items-center gap-1 text-sm font-medium text-emerald-300 hover:text-emerald-200 underline underline-offset-4">
      {children}<ArrowUpRight size={13} />
    </a>
  )
}

export default function FoundryWorkbench() {
  return (
    <div className="space-y-8">
      <header className="rounded-2xl border border-emerald-400/20 bg-gradient-to-br from-emerald-950/70 to-slate-900 p-6 md:p-8">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div className="max-w-3xl">
            <p className="text-xs font-semibold uppercase tracking-[0.2em] text-emerald-300">River Ways Enterprise · Internal Engineering</p>
            <h2 className="mt-2 text-3xl font-semibold tracking-tight text-white">Avenize Foundry</h2>
            <p className="mt-3 max-w-2xl text-sm leading-6 text-slate-300">
              The protected environment for designing, building, testing, upgrading and proving Avenize changes before they are integrated into the customer platform.
            </p>
          </div>
          <div className="rounded-xl border border-emerald-300/20 bg-emerald-300/10 px-3 py-2 text-xs font-semibold text-emerald-200">
            Permanent engineering capability
          </div>
        </div>
        <div className="mt-6 flex flex-wrap gap-3">
          <ResourceLink href={`${ROOT}/pull/1220`}>Foundry implementation PR #1220</ResourceLink>
          <ResourceLink href={`${ROOT}/tree/${BRANCH}/docs/engineering`}>Engineering records</ResourceLink>
          <ResourceLink href={`${ROOT}/actions`}>GitHub Actions evidence</ResourceLink>
        </div>
      </header>

      <section>
        <div className="mb-4 flex flex-wrap items-end justify-between gap-3">
          <div>
            <h3 className="text-lg font-semibold text-white">Engineering work areas</h3>
            <p className="mt-1 text-sm text-slate-400">A controlled lifecycle, not a second copy of the production application.</p>
          </div>
          <span className="text-xs text-slate-500">Build away from production · prove before integration</span>
        </div>
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          {WORK_AREAS.map(({ title, icon: Icon, description, output }) => (
            <article key={title} className="rounded-xl border border-white/10 bg-white/[0.03] p-5">
              <div className="flex items-center gap-3">
                <span className="grid h-10 w-10 place-items-center rounded-lg border border-emerald-400/20 bg-emerald-400/10 text-emerald-300">
                  <Icon size={19} />
                </span>
                <h4 className="font-semibold text-white">{title}</h4>
              </div>
              <p className="mt-3 text-sm leading-6 text-slate-400">{description}</p>
              <p className="mt-4 border-t border-white/10 pt-3 text-xs text-slate-300">
                <span className="text-slate-500">Required output · </span>{output}
              </p>
            </article>
          ))}
        </div>
      </section>

      <section className="rounded-2xl border border-white/10 bg-white/[0.03] p-5 md:p-6">
        <h3 className="text-lg font-semibold text-white">Evidence-based feature lifecycle</h3>
        <p className="mt-1 text-sm text-slate-400">A feature cannot skip a state because code exists or a build succeeds.</p>
        <div className="mt-5 flex flex-wrap gap-2">
          {LIFECYCLE.map((state, index) => (
            <div key={state} className="flex items-center gap-2 rounded-lg border border-white/10 bg-slate-950/60 px-3 py-2">
              <span className="text-[10px] font-bold text-emerald-300">{String(index + 1).padStart(2, '0')}</span>
              <span className="text-xs font-medium text-slate-200">{state}</span>
            </div>
          ))}
        </div>
      </section>

      <section className="grid gap-4 lg:grid-cols-2">
        <div className="rounded-xl border border-white/10 bg-white/[0.03] p-5">
          <div className="flex items-center gap-2 text-white"><BookOpen size={17} className="text-emerald-300"/><h3 className="font-semibold">Engineering templates</h3></div>
          <p className="mt-2 text-sm text-slate-400">Use the same evidence standard for every feature, fix and upgrade.</p>
          <div className="mt-4 space-y-3">
            <div><ResourceLink href={DOC('docs/engineering/FOUNDRY_FEATURE_WORK_ITEM_TEMPLATE.md')}>Feature work item template</ResourceLink></div>
            <div><ResourceLink href={DOC('docs/engineering/FOUNDRY_RISK_BASED_TEST_STRATEGY.md')}>Risk-based test strategy</ResourceLink></div>
            <div><ResourceLink href={DOC('docs/engineering/FOUNDRY_RELEASE_CERTIFICATION_TEMPLATE.md')}>Release certification record</ResourceLink></div>
            <div><ResourceLink href={DOC('docs/engineering/AVENIZE_FOUNDRY_CHARTER.md')}>Permanent Foundry charter</ResourceLink></div>
          </div>
        </div>
        <div className="rounded-xl border border-white/10 bg-white/[0.03] p-5">
          <div className="flex items-center gap-2 text-white"><ClipboardCheck size={17} className="text-emerald-300"/><h3 className="font-semibold">Environment safeguards</h3></div>
          <ul className="mt-3 space-y-2 text-sm leading-6 text-slate-400">
            <li>• Local and automated tests use synthetic fixtures.</li>
            <li>• Preview uses a dedicated non-production Supabase project.</li>
            <li>• Preview isolation is checked before the Vercel build.</li>
            <li>• Production customer data and secrets stay outside Foundry.</li>
            <li>• Payments, DNS, production releases and destructive actions remain separately authorized.</li>
          </ul>
        </div>
      </section>

      <footer className="rounded-xl border border-amber-300/20 bg-amber-300/[0.06] p-4">
        <div className="flex items-start gap-3">
          <Wrench size={18} className="mt-0.5 shrink-0 text-amber-300" />
          <div>
            <h3 className="text-sm font-semibold text-amber-100">Control-plane boundary</h3>
            <p className="mt-1 text-sm leading-6 text-slate-300">
              This first workbench surface is an internal navigation and governance view. It does not execute deployments, mutate customer data, run payments, or grant repository permissions. Live CI, pull-request and release evidence remains authoritative in the linked systems.
            </p>
          </div>
        </div>
      </footer>
    </div>
  )
}
