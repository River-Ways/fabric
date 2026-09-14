import { useMemo, useState } from 'react'
import { AlertTriangle, ArrowRight, ClipboardCheck, Clock3, DollarSign, FileWarning, Filter, RefreshCw, ShieldCheck, Ship, UserRoundCheck, Users, XCircle } from 'lucide-react'
import { Badge } from '../components/ui/badge'
import { Button } from '../components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '../components/ui/card'

type DeskId = 'port' | 'coi' | 'churn'

type Desk = {
  id: DeskId
  title: string
  eyebrow: string
  description: string
  icon: typeof Ship
  accent: string
  signals: string[]
  emptyTitle: string
  emptyDescription: string
}

const desks: Desk[] = [
  {
    id: 'port',
    title: 'Detention & Demurrage Port Audit Desk',
    eyebrow: 'Cost leakage',
    description: 'Continuously reconcile shipment events, free time, rates and invoices to surface avoidable port charges and build dispute-ready evidence.',
    icon: Ship,
    accent: 'bg-sky-50 text-sky-700',
    signals: ['Free-time expiry', 'Event mismatch', 'Rate anomaly', 'Invoice exception'],
    emptyTitle: 'No port exceptions are open',
    emptyDescription: 'Connect shipment events and port invoices to begin automatic audit detection.',
  },
  {
    id: 'coi',
    title: 'Subcontractor COI Compliance Desk',
    eyebrow: 'Exposure control',
    description: 'Track certificates, coverage requirements and expiration windows before an uninsured subcontractor becomes an operational or liability problem.',
    icon: ShieldCheck,
    accent: 'bg-emerald-50 text-emerald-700',
    signals: ['Expiring soon', 'Expired', 'Missing COI', 'Coverage gap'],
    emptyTitle: 'No compliance exceptions are open',
    emptyDescription: 'Import subcontractors and certificate records to start expiration and coverage monitoring.',
  },
  {
    id: 'churn',
    title: 'Involuntary Churn & Silent Recovery Desk',
    eyebrow: 'Revenue recovery',
    description: 'Detect payment failure, inactivity and declining customer signals early, then turn them into owned recovery actions before revenue becomes lost.',
    icon: RefreshCw,
    accent: 'bg-violet-50 text-violet-700',
    signals: ['Payment failure', 'Usage decline', 'Dormant account', 'Contract risk'],
    emptyTitle: 'No recovery cases are open',
    emptyDescription: 'Connect customer, billing and activity signals to begin automatic churn-risk detection.',
  },
]

const signalIcons = [AlertTriangle, Clock3, FileWarning, XCircle]

function Metric({ label, value, icon: Icon, tone = '' }: { label: string; value: string; icon: typeof DollarSign; tone?: string }) {
  return (
    <Card className="min-w-0">
      <CardContent className="flex items-center justify-between gap-4 pt-5">
        <div>
          <p className="text-xs font-medium text-[var(--av-text-muted)]">{label}</p>
          <p className="mt-1 text-2xl font-semibold tracking-tight text-[var(--av-text)]">{value}</p>
        </div>
        <div className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl ${tone || 'bg-[var(--av-surface-muted)] text-[var(--av-text)]'}`}>
          <Icon size={18} />
        </div>
      </CardContent>
    </Card>
  )
}

export default function OperationalIntelligenceDesks() {
  const [active, setActive] = useState<DeskId>('port')
  const [filter, setFilter] = useState('all')
  const desk = desks.find((item) => item.id === active) ?? desks[0]
  const Icon = desk.icon

  const signalRows = useMemo(() => desk.signals.map((signal, index) => ({
    signal,
    icon: signalIcons[index],
    count: 0,
  })), [desk])

  return (
    <div className="min-h-full bg-[var(--av-background,#f8fafc)] px-4 py-6 md:px-6 lg:px-8">
      <div className="mx-auto max-w-[1500px] space-y-6">
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div className="max-w-3xl">
            <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-[0.14em] text-[var(--av-primary)]">
              <ClipboardCheck size={15} /> Operational intelligence
            </div>
            <h1 className="mt-2 text-2xl font-semibold tracking-tight text-[var(--av-text)] md:text-3xl">Exception-to-outcome desks</h1>
            <p className="mt-2 max-w-2xl text-sm leading-6 text-[var(--av-text-muted)]">Avenize watches business signals, identifies exposure or leakage, assigns the next move and measures the resulting recovery. These desks are designed for action, not reporting.</p>
          </div>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline"><Filter size={15} /> Filters</Button>
            <Button variant="outline"><RefreshCw size={15} /> Refresh signals</Button>
          </div>
        </div>

        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
          <Metric label="Open exceptions" value="0" icon={AlertTriangle} tone="bg-amber-50 text-amber-700" />
          <Metric label="Value at risk" value="₦0" icon={DollarSign} tone="bg-rose-50 text-rose-700" />
          <Metric label="Recovery opportunities" value="0" icon={RefreshCw} tone="bg-violet-50 text-violet-700" />
          <Metric label="Assigned actions" value="0" icon={UserRoundCheck} tone="bg-emerald-50 text-emerald-700" />
        </div>

        <Card>
          <CardContent className="p-2">
            <div className="grid gap-2 md:grid-cols-3">
              {desks.map((item) => {
                const ItemIcon = item.icon
                const selected = item.id === active
                return (
                  <button key={item.id} onClick={() => setActive(item.id)} className={`rounded-xl p-4 text-left transition-colors ${selected ? 'bg-[var(--av-surface-muted)] ring-1 ring-[var(--av-border)]' : 'hover:bg-[var(--av-surface-muted)]'}`}>
                    <div className="flex items-start justify-between gap-3">
                      <span className={`flex h-9 w-9 items-center justify-center rounded-lg ${item.accent}`}><ItemIcon size={17} /></span>
                      {selected && <Badge variant="secondary">Active desk</Badge>}
                    </div>
                    <p className="mt-3 text-[11px] font-semibold uppercase tracking-wider text-[var(--av-text-muted)]">{item.eyebrow}</p>
                    <p className="mt-1 text-sm font-semibold text-[var(--av-text)]">{item.title}</p>
                  </button>
                )
              })}
            </div>
          </CardContent>
        </Card>

        <div className="grid gap-6 xl:grid-cols-[minmax(0,1fr)_360px]">
          <Card>
            <CardHeader className="border-b border-[var(--av-border)]">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                <div>
                  <div className="flex items-center gap-2">
                    <span className={`flex h-9 w-9 items-center justify-center rounded-lg ${desk.accent}`}><Icon size={17} /></span>
                    <div>
                      <CardTitle>{desk.title}</CardTitle>
                      <CardDescription>{desk.description}</CardDescription>
                    </div>
                  </div>
                </div>
                <Badge variant="outline">Monitoring ready</Badge>
              </div>
              <div className="flex flex-wrap gap-2 pt-3">
                {(['all', ...desk.signals] as string[]).map((item) => (
                  <button key={item} onClick={() => setFilter(item)} className={`rounded-full border px-3 py-1.5 text-xs font-medium transition-colors ${filter === item ? 'border-[var(--av-primary)] bg-[var(--av-primary)] text-white' : 'border-[var(--av-border)] text-[var(--av-text-muted)] hover:bg-[var(--av-surface-muted)]'}`}>
                    {item === 'all' ? 'All signals' : item}
                  </button>
                ))}
              </div>
            </CardHeader>
            <CardContent className="p-0">
              <div className="flex min-h-[300px] flex-col items-center justify-center px-6 py-12 text-center">
                <div className={`flex h-12 w-12 items-center justify-center rounded-2xl ${desk.accent}`}><Icon size={21} /></div>
                <h2 className="mt-4 text-sm font-semibold text-[var(--av-text)]">{desk.emptyTitle}</h2>
                <p className="mt-1 max-w-md text-sm leading-6 text-[var(--av-text-muted)]">{desk.emptyDescription}</p>
                <Button className="mt-5">Connect data source <ArrowRight size={15} /></Button>
              </div>
            </CardContent>
          </Card>

          <div className="space-y-4">
            <Card>
              <CardHeader>
                <CardTitle>Signal coverage</CardTitle>
                <CardDescription>Detection rules waiting for customer data.</CardDescription>
              </CardHeader>
              <CardContent className="space-y-2">
                {signalRows.map(({ signal, icon: SignalIcon, count }) => (
                  <div key={signal} className="flex items-center justify-between rounded-xl bg-[var(--av-surface-muted)] px-3 py-3">
                    <div className="flex items-center gap-2.5">
                      <SignalIcon size={15} className="text-[var(--av-text-muted)]" />
                      <span className="text-xs font-medium text-[var(--av-text)]">{signal}</span>
                    </div>
                    <Badge variant="secondary">{count}</Badge>
                  </div>
                ))}
              </CardContent>
            </Card>

            <Card>
              <CardHeader>
                <CardTitle>Operating model</CardTitle>
                <CardDescription>The desk moves each exception through the same controlled loop.</CardDescription>
              </CardHeader>
              <CardContent>
                <div className="space-y-3">
                  {['Detect signal', 'Validate against business rules', 'Assign owner', 'Execute recovery', 'Measure outcome'].map((step, index) => (
                    <div key={step} className="flex items-center gap-3">
                      <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-[var(--av-surface-muted)] text-[11px] font-semibold text-[var(--av-text-muted)]">{index + 1}</span>
                      <span className="text-xs font-medium text-[var(--av-text)]">{step}</span>
                    </div>
                  ))}
                </div>
              </CardContent>
            </Card>
          </div>
        </div>

        <Card className="border-dashed">
          <CardContent className="flex flex-col gap-4 p-5 md:flex-row md:items-center md:justify-between">
            <div className="flex items-start gap-3">
              <Users size={18} className="mt-0.5 text-[var(--av-primary)]" />
              <div>
                <p className="text-sm font-semibold text-[var(--av-text)]">Built for accountable operations</p>
                <p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]">Every desk can become a shared queue with ownership, SLA, evidence, audit history and measured financial impact.</p>
              </div>
            </div>
            <Button variant="outline" size="sm">Configure desk rules <ArrowRight size={14} /></Button>
          </CardContent>
        </Card>
      </div>
    </div>
  )
}
