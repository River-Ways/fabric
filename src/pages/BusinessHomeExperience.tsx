import { useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { ArrowRight, X } from 'lucide-react'
import BusinessCommandCenter from '../components/BusinessCommandCenter'
import AttendanceQuickAction from '../components/AttendanceQuickAction'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useExperienceContext } from '../lib/useExperienceContext'
import type { ToolKey } from '../lib/useToolAccess'
import { deriveFunction, deriveSeniority, functionLabel, getFunctionHome, seniorityLabel } from '../lib/functionHome'
import {
  fetchBusinessBrain,
  fetchBusinessHealth,
  fetchOpenRecommendations,
  fetchValueLedger,
  type BusinessBrain,
  type BusinessHealth,
  type Recommendation,
  type ValueLedger,
} from '../lib/businessOS'

interface ActionItem { id: string; title: string; to: string; tone: 'red' | 'amber' | 'blue'; detail?: string }

const FIRST_WIN_GUIDANCE: Partial<Record<string, { title: string; description: string; action: string; to: string; tool: ToolKey }>> = {
  visibility: { title: 'Get a clear view of your business', description: 'Start with a simple overview of performance, activity and what needs attention.', action: 'Open business reports', to: '/app/reports', tool: 'reports' },
  sales: { title: 'Capture your next opportunity', description: 'Start by adding a real lead or customer request and keep the next step visible.', action: 'Open your CRM', to: '/app/crm', tool: 'crm' },
  operations: { title: 'Move your work forward', description: 'Create a project or task so the next piece of work has an owner and a clear status.', action: 'Open projects', to: '/app/projects', tool: 'projects' },
  finance: { title: 'See where the money stands', description: 'Start with your finance workspace to record income, expenses and what is due.', action: 'Open finance', to: '/app/finance', tool: 'finance' },
  people: { title: 'Bring your team together', description: 'Review your people directory and invite the colleagues who need to work with you.', action: 'Open people', to: '/app/people', tool: 'people' },
}

export default function BusinessHomeExperience() {
  const { session, staff, membership } = useAuth()
  const navigate = useNavigate()
  const ctx = useExperienceContext()
  const bid = staff?.business_id ?? null
  const [brain, setBrain] = useState<BusinessBrain | null>(null)
  const [health, setHealth] = useState<BusinessHealth | null>(null)
  const [recommendations, setRecommendations] = useState<Recommendation[]>([])
  const [ledger, setLedger] = useState<ValueLedger | null>(null)
  const [actions, setActions] = useState<ActionItem[]>([])
  const [showFirstWin, setShowFirstWin] = useState(false)
  const firstWin = typeof session?.user?.user_metadata?.first_win === 'string' ? session.user.user_metadata.first_win : ''
  const firstWinGuide = FIRST_WIN_GUIDANCE[firstWin]
  const firstWinToolActive = firstWinGuide ? ctx.isToolActive(firstWinGuide.tool) : false
  const firstWinAction = firstWinToolActive ? firstWinGuide?.action : 'Review workspace tools'
  const firstWinDestination = firstWinToolActive ? firstWinGuide?.to : '/app/settings/workspace'

  const fn = useMemo(() => deriveFunction(staff?.job_title, staff?.department, ctx.activeTools ?? []), [staff?.job_title, staff?.department, ctx.activeTools])
  const sen = useMemo(() => deriveSeniority(staff?.active_role ?? staff?.role ?? null), [staff?.active_role, staff?.role])
  const homeConfig = useMemo(() => getFunctionHome(fn, sen), [fn, sen])

  useEffect(() => {
    if (!session?.user?.id || !firstWinGuide) { setShowFirstWin(false); return }
    try {
      setShowFirstWin(window.localStorage.getItem(`avenize_first_win_dismissed_${session.user.id}`) !== 'true')
    } catch {
      setShowFirstWin(true)
    }
  }, [session?.user?.id, firstWinGuide])

  useEffect(() => {
    // Membership resolution is authoritative. Do not start tenant-scoped
    // queries while auth is still hydrating or before staff membership exists.
    if (membership !== 'member' || !session?.user?.id || !bid) {
      setBrain(null)
      setHealth(null)
      setRecommendations([])
      setLedger(null)
      setActions([])
      return
    }

    let active = true
    const load = async () => {
      const [brainResult, healthResult, recommendationsResult, ledgerResult, approvalsResult, tasksResult] = await Promise.all([
        fetchBusinessBrain(bid).catch(() => null),
        fetchBusinessHealth(bid).catch(() => null),
        fetchOpenRecommendations(bid, 20).catch(() => []),
        fetchValueLedger(bid).catch(() => null),
        supabase.from('approvals').select('id, description, status').eq('business_id', bid).eq('status', 'pending').limit(5),
        supabase.from('tasks').select('id, title, due_date').eq('business_id', bid).neq('status', 'done').limit(8),
      ])
      if (!active) return
      setBrain(brainResult)
      setHealth(healthResult)
      setRecommendations(recommendationsResult ?? [])
      setLedger(ledgerResult)

      const next: ActionItem[] = []
      if (!approvalsResult.error) {
        ;(approvalsResult.data ?? []).forEach((item: any) => next.push({ id: item.id, title: item.description || 'Approval needed', to: '/app/approvals', tone: 'red', detail: 'Needs your approval' }))
      }
      if (!tasksResult.error) {
        ;(tasksResult.data ?? []).forEach((item: any) => {
          const overdue = item.due_date && new Date(item.due_date).getTime() < Date.now()
          next.push({ id: item.id, title: item.title, to: '/app/tasks', tone: overdue ? 'red' : 'amber', detail: overdue ? 'Overdue — act now' : 'Assigned to you' })
        })
      }
      setActions(next)
    }
    void load()
    return () => { active = false }
  }, [bid, membership, session?.user?.id])

  return (
    <main aria-label={`${functionLabel(fn)} home`} className="av-business-home" data-avenize-home="true" style={{ background: 'var(--av-home-bg)', minHeight: '100%' }}>
      <div className="max-w-6xl mx-auto px-4 sm:px-6 lg:px-8 pt-6 pb-10 space-y-4">
        {membership === 'member' && staff?.id && <AttendanceQuickAction staffId={staff.id} />}
        {membership === 'member' && !ctx.loading && firstWinGuide && showFirstWin && (
          <section className="flex flex-col gap-4 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 sm:flex-row sm:items-center sm:justify-between" aria-label="Your first business outcome">
            <div className="min-w-0">
              <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Your first win</p>
              <h2 className="mt-1 text-lg font-semibold text-[var(--av-text)]">{firstWinGuide.title}</h2>
              <p className="mt-1 max-w-2xl text-sm text-[var(--av-text-secondary)]">{firstWinToolActive ? firstWinGuide.description : `${firstWinGuide.description} The related tool is not currently active in this workspace; review available tools before starting.`}</p>
            </div>
            <div className="flex shrink-0 items-center gap-2">
              <button type="button" onClick={() => navigate(firstWinDestination || '/app')} className="inline-flex min-h-11 items-center gap-2 rounded-lg bg-[var(--av-primary)] px-4 text-sm font-semibold text-white">
                {firstWinAction} <ArrowRight size={16} />
              </button>
              <button type="button" onClick={() => { try { window.localStorage.setItem(`avenize_first_win_dismissed_${session?.user?.id}`, 'true') } catch { /* best effort */ }; setShowFirstWin(false) }} className="inline-flex min-h-11 w-11 items-center justify-center rounded-lg border border-[var(--av-border)] text-[var(--av-text-muted)]" aria-label="Dismiss first win guidance">
                <X size={16} />
              </button>
            </div>
          </section>
        )}
        <BusinessCommandCenter
          brain={brain}
          health={health}
          recommendations={recommendations}
          ledger={ledger}
          actions={actions}
          functionLabel={functionLabel(fn)}
          seniorityLabel={seniorityLabel(sen)}
          homeConfig={homeConfig}
        />
      </div>
    </main>
  )
}
