import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { getFirstWinGuidance } from '../lib/firstWinGuidance'
import BusinessCommandCenter from '../components/BusinessCommandCenter'
import AttendanceQuickAction from '../components/AttendanceQuickAction'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useExperienceContext } from '../lib/useExperienceContext'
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

export default function BusinessHomeExperience() {
  const { session, staff, membership } = useAuth()
  const ctx = useExperienceContext()
  const bid = staff?.business_id ?? null
  const [brain, setBrain] = useState<BusinessBrain | null>(null)
  const [health, setHealth] = useState<BusinessHealth | null>(null)
  const [recommendations, setRecommendations] = useState<Recommendation[]>([])
  const [ledger, setLedger] = useState<ValueLedger | null>(null)
  const [actions, setActions] = useState<ActionItem[]>([])

  const fn = useMemo(() => deriveFunction(staff?.job_title, staff?.department, ctx.activeTools ?? []), [staff?.job_title, staff?.department, ctx.activeTools])
  const sen = useMemo(() => deriveSeniority(staff?.active_role ?? staff?.role ?? null), [staff?.active_role, staff?.role])
  const homeConfig = useMemo(() => getFunctionHome(fn, sen), [fn, sen])

  const firstWinKey = session?.user?.id ? `avenize_first_win_dismissed_${session.user.id}` : null
  const [firstWinDismissed, setFirstWinDismissed] = useState(false)
  const firstWinPriority = typeof session?.user?.user_metadata?.first_win === 'string' ? session.user.user_metadata.first_win : ''
  const firstWinGuide = getFirstWinGuidance(firstWinPriority)
  const firstWinToolActive = firstWinGuide ? ctx.isToolActive(firstWinGuide.tool) : false

  useEffect(() => {
    if (!firstWinKey) { setFirstWinDismissed(false); return }
    try { setFirstWinDismissed(window.localStorage.getItem(firstWinKey) === 'true') } catch { setFirstWinDismissed(false) }
  }, [firstWinKey])

  const dismissFirstWin = () => {
    setFirstWinDismissed(true)
    if (!firstWinKey) return
    try { window.localStorage.setItem(firstWinKey, 'true') } catch { /* dismissal is best-effort */ }
  }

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
        {membership === 'member' && firstWinGuide && !firstWinDismissed && (
          <section aria-label="Your first win" className="av-card p-5">
            <div className="flex items-start justify-between gap-3">
              <div className="min-w-0">
                <p className="text-xs font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">Your first win</p>
                <h2 className="mt-1 text-lg font-semibold text-[var(--av-text)]">{firstWinGuide.title}</h2>
                <p className="mt-1 text-sm leading-6 text-[var(--av-text-secondary)]">{firstWinGuide.description}</p>
                <Link to={firstWinToolActive ? firstWinGuide.to : '/app/settings/workspace'} className="mt-3 inline-flex min-h-11 items-center rounded-lg bg-[var(--av-primary)] px-4 text-sm font-medium text-white hover:bg-[var(--av-primary-hover)]">
                  {firstWinToolActive ? firstWinGuide.action : 'Review workspace tools'}
                </Link>
              </div>
              <button type="button" onClick={dismissFirstWin} aria-label="Dismiss first win guidance" className="inline-flex min-h-11 w-11 shrink-0 items-center justify-center rounded-lg border border-[var(--av-border)] text-[var(--av-text-muted)]">×</button>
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
