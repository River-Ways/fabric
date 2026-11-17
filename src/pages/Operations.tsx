import { formatDate, formatNumber, formatCurrency } from '../lib/format'
import AvenizeState from '../components/AvenizeState'
import { AvenizeSegmentedControl } from '../components/AvenizeSegmentedControl'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useState, useEffect } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import {
  Building2, FileText, GitBranch, AlertTriangle, CheckCircle2, Plus, Loader2, Pin, Users, Briefcase, Shield, ScrollText, TrendingUp,
  AlertCircle, Bell, BookOpen, Scale, Archive, User, Calendar
} from 'lucide-react'

type OpsTab = 'overview' | 'announcements' | 'issues' | 'sops' | 'workflows' | 'compliance' | 'documents' | 'departments'

export default function Operations() {
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const businessId = activeBusinessId ?? undefined
  const [activeStaffId, setActiveStaffId] = useState<string | null>(null)
  const [staffContextLoading, setStaffContextLoading] = useState(false)
  const [staffContextError, setStaffContextError] = useState<string | null>(null)
  const [activeTab, setActiveTab] = useState<OpsTab>('overview')
  

  useEffect(() => {
    let cancelled = false
    setActiveStaffId(null)
    setStaffContextError(null)
    if (!businessId || !staff?.user_id) {
      setStaffContextLoading(false)
      return
    }
    setStaffContextLoading(true)
    supabase.from('staff').select('id')
      .eq('business_id', businessId)
      .eq('user_id', staff.user_id)
      .maybeSingle()
      .then(({ data, error }) => {
        if (cancelled) return
        if (error) {
          console.error('Operations staff profile lookup failed:', error)
          setActiveStaffId(null)
          setStaffContextError('We could not verify your employee profile. You can continue viewing operations, but publishing announcements and reporting issues are paused.')
        } else {
          setActiveStaffId(data?.id ?? null)
        }
        setStaffContextLoading(false)
      }, (error: unknown) => {
        if (cancelled) return
        console.error('Operations staff profile lookup failed:', error)
        setActiveStaffId(null)
        setStaffContextError('We could not verify your employee profile. You can continue viewing operations, but publishing announcements and reporting issues are paused.')
        setStaffContextLoading(false)
      })
    return () => { cancelled = true }
  }, [businessId, staff?.user_id])

  const tabs = [
    { id: 'overview', label: 'Overview', icon: TrendingUp },
    { id: 'announcements', label: 'Announcements', icon: Bell },
    { id: 'issues', label: 'Issues', icon: AlertCircle },
    { id: 'sops', label: 'SOPs', icon: BookOpen },
    { id: 'workflows', label: 'Workflows', icon: GitBranch },
    { id: 'compliance', label: 'Compliance', icon: Scale },
    { id: 'documents', label: 'Documents', icon: Archive },
    { id: 'departments', label: 'Departments', icon: Building2 },
  ]

  if (!businessId) return <AvenizeState kind="empty" title="Choose a business workspace" description="Select a subsidiary to view and manage its operating work." />

  return (
    <div className="pb-20">
      <AvenizePageHeader title="Operations" description="Processes, compliance & organization" />

      <AvenizeSegmentedControl label="Operations sections" items={tabs} value={activeTab} onChange={(value) => setActiveTab(value as OpsTab)} className="mb-6" />
      {staffContextLoading && <p role="status" className="mb-4 text-sm text-[var(--av-text-secondary)]">Checking your employee profile for publishing and reporting actions…</p>}
      {staffContextError && <p role="status" className="mb-4 rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning)]/5 px-4 py-3 text-sm text-[var(--av-text-secondary)]">{staffContextError}</p>}
      {!staffContextLoading && !staffContextError && !activeStaffId && ['announcements', 'issues'].includes(activeTab) && <p role="status" className="mb-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">Your employee profile is not linked to this workspace. You can still view records, but publishing and issue reporting require a workspace employee profile.</p>}

      {activeTab === 'overview' && <OverviewTab key={businessId} businessId={businessId} staff={staff} onNavigate={(t) => setActiveTab(t)} />}
      {activeTab === 'announcements' && <AnnouncementsTab key={businessId} businessId={businessId} staffId={activeStaffId ?? undefined} />}
      {activeTab === 'issues' && <IssuesTab key={businessId} businessId={businessId} staffId={activeStaffId ?? undefined} />}
      {activeTab === 'sops' && <SOPsTab key={businessId} businessId={businessId} />}
      {activeTab === 'workflows' && <WorkflowsTab key={businessId} businessId={businessId} />}
      {activeTab === 'compliance' && <ComplianceTab key={businessId} businessId={businessId} />}
      {activeTab === 'documents' && <DocumentsTab key={businessId} businessId={businessId} />}
      {activeTab === 'departments' && <DepartmentsTab key={businessId} businessId={businessId} />}
    </div>
  )
}

// Overview Tab
function OverviewTab({ businessId, onNavigate }: { businessId?: string; staff: any; onNavigate: (tab: OpsTab) => void }) {
  const [stats, setStats] = useState<any>({
    openIssues: 0,
    pendingCompliance: 0,
    activeSOPs: 0,
    pendingApprovals: 0,
  })
  const [recentAnnouncements, setRecentAnnouncements] = useState<any[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (!businessId) return
    loadStats()
  }, [businessId])

  async function loadStats() {
    setLoading(true)
    try {
      const [issuesRes, complianceRes, sopsRes, announcementsRes] = await Promise.all([
        supabase.from('issues').select('id', { count: 'exact' }).eq('status', 'open').eq('business_id', businessId),
        supabase.from('compliance_items').select('id', { count: 'exact' }).in('status', ['pending', 'non_compliant']).eq('business_id', businessId),
        supabase.from('standard_procedures').select('id', { count: 'exact' }).eq('status', 'active').eq('business_id', businessId),
        supabase.from('announcements').select('*').eq('business_id', businessId).order('created_at', { ascending: false }).limit(3),
      ])
      setStats({
        openIssues: issuesRes.count || 0,
        pendingCompliance: complianceRes.count || 0,
        activeSOPs: sopsRes.count || 0,
        pendingApprovals: 0,
      })
      setRecentAnnouncements(announcementsRes.data || [])
    } catch (err) {
      console.error(err)
    }
    setLoading(false)
  }

  if (loading) return <AvenizeState kind="loading" title="Preparing operations" description="Loading your operating workspace and current work." />

  return (
    <div>
      {/* Stats Grid */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-danger-soft)]/10 flex items-center justify-center">
              <AlertCircle size={20} className="text-[var(--av-danger)]" />
            </div>
            <div className="text-2xl font-bold">{stats.openIssues}</div>
          </div>
          <div className="text-sm text-[var(--av-text)]">Open Issues</div>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-warning-soft)]/10 flex items-center justify-center">
              <Scale size={20} className="text-[var(--av-warning)]" />
            </div>
            <div className="text-2xl font-bold">{stats.pendingCompliance}</div>
          </div>
          <div className="text-sm text-[var(--av-text)]">Compliance Items</div>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-success-soft)]/10 flex items-center justify-center">
              <BookOpen size={20} className="text-[var(--av-success)]" />
            </div>
            <div className="text-2xl font-bold">{stats.activeSOPs}</div>
          </div>
          <div className="text-sm text-[var(--av-text)]">Active SOPs</div>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
              <GitBranch size={20} className="text-[var(--av-primary)]" />
            </div>
            <div className="text-2xl font-bold">{stats.pendingApprovals}</div>
          </div>
          <div className="text-sm text-[var(--av-text)]">Pending Approvals</div>
        </div>
      </div>

      {/* Quick Actions */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <h3 className="font-medium mb-3">Quick Actions</h3>
          <div className="grid grid-cols-2 gap-2">
            <button onClick={() => onNavigate('issues')} className="flex items-center gap-2 p-3 rounded-xl hover:bg-[var(--av-surface-2)] text-left">
              <Plus size={18} className="text-[var(--av-primary)]" />
              <span className="text-sm">Report Issue</span>
            </button>
            <button onClick={() => onNavigate('announcements')} className="flex items-center gap-2 p-3 rounded-xl hover:bg-[var(--av-surface-2)] text-left">
              <Bell size={18} className="text-[var(--av-primary)]" />
              <span className="text-sm">Announcement</span>
            </button>
            <button onClick={() => onNavigate('sops')} className="flex items-center gap-2 p-3 rounded-xl hover:bg-[var(--av-surface-2)] text-left">
              <FileText size={18} className="text-[var(--av-primary)]" />
              <span className="text-sm">New SOP</span>
            </button>
            <button onClick={() => onNavigate('compliance')} className="flex items-center gap-2 p-3 rounded-xl hover:bg-[var(--av-surface-2)] text-left">
              <ScrollText size={18} className="text-[var(--av-primary)]" />
              <span className="text-sm">Compliance</span>
            </button>
          </div>
        </div>

        {/* Recent Announcements */}
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <h3 className="font-medium mb-3">Recent Announcements</h3>
          {recentAnnouncements.length === 0 ? (
            <p className="text-sm text-[var(--av-text)] py-4 text-center">No announcements yet</p>
          ) : (
            <div className="space-y-3">
              {recentAnnouncements.map((ann) => (
                <div key={ann.id} className="p-3 bg-[var(--av-surface-2)] rounded-xl">
                  <div className="flex items-center gap-2">
                    {ann.priority === 'urgent' && <span className="text-xs bg-[var(--av-danger-soft)] text-[var(--av-danger)] px-2 py-0.5 rounded">Urgent</span>}
                    {ann.is_pinned && <Pin size={12} className="text-[var(--av-warning)]" />}
                  </div>
                  <p className="font-medium text-sm mt-1">{ann.title}</p>
                  <p className="text-xs text-[var(--av-text)] mt-1">{formatDate(new Date(ann.created_at))}</p>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  )
}

// Announcements Tab
function AnnouncementsTab({ businessId, staffId }: { businessId?: string; staffId?: string }) {
  const [announcements, setAnnouncements] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    title: '',
    content: '',
    category: 'general',
    priority: 'normal',
    is_pinned: false,
  })

  useEffect(() => {
    loadAnnouncements()
  }, [])

  async function loadAnnouncements() {
    setLoading(true)
    const { data } = await supabase
      .from('announcements')
      .select('*')
      .eq('business_id', businessId)
      .order('created_at', { ascending: false })
    setAnnouncements(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !staffId) { showToast('Your account needs an employee profile in this workspace to publish announcements.', 'error'); return }
    const { error } = await supabase.from('announcements').insert({
      ...form,
      business_id: businessId,
      created_by: staffId,
    })
    if (error) { showToast('Could not publish the announcement. Please try again.', 'error'); return }
    showToast('Announcement published!', 'success')
    setShowForm(false)
    setForm({ title: '', content: '', category: 'general', priority: 'normal', is_pinned: false })
    loadAnnouncements()
  }

  const priorityColors: Record<string, string> = {
    low: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
    normal: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    high: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    urgent: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Company Announcements</h2>
        <button
          onClick={() => setShowForm(!showForm)}
          disabled={!staffId}
          title={!staffId ? 'An employee profile in this workspace is required to publish.' : undefined}
          className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm disabled:opacity-50 disabled:cursor-not-allowed"
        >
          <Plus size={16} /> New Announcement
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Announcement Title"
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <textarea
            placeholder="Announcement content..."
            value={form.content}
            onChange={(e) => setForm({ ...form, content: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={4}
            required
          />
          <div className="grid grid-cols-3 gap-3">
            <select value={form.category} onChange={(e) => setForm({ ...form, category: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="general">General</option>
              <option value="hr">HR</option>
              <option value="finance">Finance</option>
              <option value="it">IT</option>
              <option value="security">Security</option>
              <option value="event">Event</option>
            </select>
            <select value={form.priority} onChange={(e) => setForm({ ...form, priority: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="low">Low Priority</option>
              <option value="normal">Normal</option>
              <option value="high">High</option>
              <option value="urgent">Urgent</option>
            </select>
            <label className="flex items-center gap-2 text-sm">
              <input type="checkbox" checked={form.is_pinned} onChange={(e) => setForm({ ...form, is_pinned: e.target.checked })} className="rounded" />
              Pin to top
            </label>
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">
            Publish Announcement
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : announcements.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Bell size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No announcements yet</p>
        </div>
      ) : (
        <div className="space-y-3">
          {announcements.map((ann) => (
            <div key={ann.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-start justify-between">
                <div className="flex-1">
                  <div className="flex items-center gap-2 mb-1">
                    {ann.is_pinned && <Pin size={14} className="text-[var(--av-warning)]" />}
                    <span className={`text-xs px-2 py-0.5 rounded-full ${priorityColors[ann.priority]}`}>{ann.priority}</span>
                    <span className="text-xs bg-[var(--av-surface-2)] px-2 py-0.5 rounded-full text-[var(--av-text)] capitalize">{ann.category}</span>
                  </div>
                  <h3 className="font-medium">{ann.title}</h3>
                  <p className="text-sm text-[var(--av-text-secondary)] mt-2">{ann.content}</p>
                  <p className="text-xs text-[var(--av-text)] mt-3">{formatDate(new Date(ann.created_at), { month: 'long', day: 'numeric', year: 'numeric' })}</p>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Issues Tab
function IssuesTab({ businessId, staffId }: { businessId?: string; staffId?: string }) {
  const [issues, setIssues] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    title: '',
    description: '',
    issue_type: 'internal',
    priority: 'medium',
    category: '',
  })

  useEffect(() => {
    loadIssues()
  }, [])

  async function loadIssues() {
    setLoading(true)
    const { data } = await supabase.from('issues').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
    setIssues(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !staffId) { showToast('Your account needs an employee profile in this workspace to report an issue.', 'error'); return }
    const { error } = await supabase.from('issues').insert({ ...form, business_id: businessId, reported_by: staffId })
    if (error) { showToast('Could not report the issue. Please try again.', 'error'); return }
    showToast('Issue reported!', 'success')
    setShowForm(false)
    setForm({ title: '', description: '', issue_type: 'internal', priority: 'medium', category: '' })
    loadIssues()
  }

  const priorityColors: Record<string, string> = {
    low: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
    medium: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    high: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    critical: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  }

  const statusColors: Record<string, string> = {
    open: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
    acknowledged: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    in_progress: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    resolved: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    closed: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Issue Tracker</h2>
        <button onClick={() => setShowForm(!showForm)} disabled={!staffId} title={!staffId ? 'An employee profile in this workspace is required to report an issue.' : undefined} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-danger-soft)] text-white text-sm disabled:opacity-50 disabled:cursor-not-allowed">
          <Plus size={16} /> Report Issue
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input type="text" placeholder="Issue title" value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <textarea placeholder="Describe the issue..." value={form.description} onChange={(e) => setForm({ ...form, description: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" rows={3} required />
          <div className="grid grid-cols-2 gap-3">
            <select value={form.issue_type} onChange={(e) => setForm({ ...form, issue_type: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="internal">Internal</option>
              <option value="bug">Bug</option>
              <option value="process">Process</option>
              <option value="compliance">Compliance</option>
              <option value="safety">Safety</option>
              <option value="customer">Customer</option>
            </select>
            <select value={form.priority} onChange={(e) => setForm({ ...form, priority: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="low">Low</option>
              <option value="medium">Medium</option>
              <option value="high">High</option>
              <option value="critical">Critical</option>
            </select>
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-danger-soft)] text-white">Submit Issue</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : issues.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <CheckCircle2 size={48} className="mx-auto text-[var(--av-success)] mb-3" />
          <p className="text-[var(--av-text)]">No open issues!</p>
          <p className="text-sm text-[var(--av-text)] mt-1">Everything is running smoothly</p>
        </div>
      ) : (
        <div className="space-y-3">
          {issues.map((issue) => (
            <div key={issue.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-start justify-between">
                <div className="flex-1">
                  <div className="flex items-center gap-2 mb-1">
                    <span className={`text-xs px-2 py-0.5 rounded-full ${priorityColors[issue.priority]}`}>{issue.priority}</span>
                    <span className={`text-xs px-2 py-0.5 rounded-full ${statusColors[issue.status]}`}>{issue.status.replace('_', ' ')}</span>
                    <span className="text-xs text-[var(--av-text)] capitalize">{issue.issue_type}</span>
                  </div>
                  <h3 className="font-medium">{issue.title}</h3>
                  <p className="text-sm text-[var(--av-text-secondary)] mt-1">{issue.description}</p>
                </div>
                <button onClick={async () => {
                  const { error } = await supabase.from('issues').update({ status: 'resolved' }).eq('id', issue.id)
                  if (error) { showToast('Could not resolve the issue. Please try again.', 'error'); return }
                  showToast('Issue resolved!', 'success')
                  loadIssues()
                }} className="text-sm text-[var(--av-success)] hover:underline">Resolve</button>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// SOPs Tab
function SOPsTab({ businessId }: { businessId?: string }) {
  const [sops, setSOPs] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    title: '',
    description: '',
    category: 'operations',
    status: 'draft',
    version: '1.0',
  })

  useEffect(() => {
    loadSOPs()
  }, [])

  async function loadSOPs() {
    setLoading(true)
    const { data } = await supabase.from('standard_procedures').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
    setSOPs(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('standard_procedures').insert({
      ...form,
      business_id: businessId,
    })
    if (error) { showToast('Could not create the SOP.', 'error'); return }
    showToast('SOP created!', 'success')
    setShowForm(false)
    setForm({ title: '', description: '', category: 'operations', status: 'draft', version: '1.0' })
    loadSOPs()
  }

  const statusColors: Record<string, string> = {
    draft: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
    review: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    approved: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    active: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    archived: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
  }

  const categoryIcons: Record<string, any> = {
    hr: Users, finance: ScrollText, operations: Briefcase, sales: TrendingUp, it: Shield, safety: AlertCircle, compliance: Scale, other: BookOpen,
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Standard Operating Procedures</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> New SOP
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="SOP Title"
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <textarea
            placeholder="Describe this procedure..."
            value={form.description}
            onChange={(e) => setForm({ ...form, description: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={3}
          />
          <div className="grid grid-cols-3 gap-3">
            <select value={form.category} onChange={(e) => setForm({ ...form, category: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="hr">HR</option>
              <option value="finance">Finance</option>
              <option value="operations">Operations</option>
              <option value="sales">Sales</option>
              <option value="it">IT</option>
              <option value="safety">Safety</option>
              <option value="compliance">Compliance</option>
              <option value="other">Other</option>
            </select>
            <select value={form.status} onChange={(e) => setForm({ ...form, status: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="draft">Draft</option>
              <option value="review">Review</option>
              <option value="approved">Approved</option>
              <option value="active">Active</option>
            </select>
            <input
              type="text"
              placeholder="Version"
              value={form.version}
              onChange={(e) => setForm({ ...form, version: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">
            Create SOP
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : sops.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <BookOpen size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No SOPs created yet</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {sops.map((sop) => {
            const Icon = categoryIcons[sop.category] || BookOpen
            return (
              <div key={sop.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
                <div className="flex items-start gap-3">
                  <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
                    <Icon size={20} className="text-[var(--av-primary)]" />
                  </div>
                  <div className="flex-1">
                    <div className="flex items-center gap-2 mb-1">
                      <span className="text-xs bg-[var(--av-surface-2)] px-2 py-0.5 rounded text-[var(--av-text)] capitalize">{sop.category}</span>
                      <span className={`text-xs px-2 py-0.5 rounded-full ${statusColors[sop.status]}`}>{sop.status}</span>
                    </div>
                    <h3 className="font-medium">{sop.title}</h3>
                    {sop.description && <p className="text-sm text-[var(--av-text)] mt-1">{sop.description}</p>}
                  </div>
                </div>
              </div>
            )
          })}
        </div>
      )}
    </div>
  )
}

// Workflows Tab
function WorkflowsTab({ businessId }: { businessId?: string }) {
  const [workflows, setWorkflows] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    name: '',
    description: '',
    workflow_type: 'custom',
    is_active: true,
  })

  useEffect(() => {
    loadWorkflows()
  }, [])

  async function loadWorkflows() {
    setLoading(true)
    const { data } = await supabase.from('process_workflows').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
    setWorkflows(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('process_workflows').insert({
      ...form,
      business_id: businessId,
      steps: [],
    })
    if (error) { showToast('Could not create the workflow.', 'error'); return }
    showToast('Workflow created!', 'success')
    setShowForm(false)
    setForm({ name: '', description: '', workflow_type: 'custom', is_active: true })
    loadWorkflows()
  }

  const typeIcons: Record<string, any> = {
    approval: CheckCircle2, onboarding: Users, offboarding: User, purchase: ScrollText, leave: Calendar, reimbursement: ScrollText, escalation: AlertTriangle, incident: AlertCircle, custom: GitBranch,
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Process Workflows</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> New Workflow
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Workflow Name"
            value={form.name}
            onChange={(e) => setForm({ ...form, name: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <textarea
            placeholder="Describe when this workflow runs..."
            value={form.description}
            onChange={(e) => setForm({ ...form, description: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={3}
          />
          <div className="grid grid-cols-2 gap-3">
            <select value={form.workflow_type} onChange={(e) => setForm({ ...form, workflow_type: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="approval">Approval</option>
              <option value="onboarding">Onboarding</option>
              <option value="offboarding">Offboarding</option>
              <option value="purchase">Purchase</option>
              <option value="leave">Leave</option>
              <option value="reimbursement">Reimbursement</option>
              <option value="escalation">Escalation</option>
              <option value="incident">Incident</option>
              <option value="custom">Custom</option>
            </select>
            <label className="flex items-center gap-2 text-sm">
              <input type="checkbox" checked={form.is_active} onChange={(e) => setForm({ ...form, is_active: e.target.checked })} className="rounded" />
              Active
            </label>
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">
            Create Workflow
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : workflows.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <GitBranch size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No workflows created</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {workflows.map((wf) => {
            const Icon = typeIcons[wf.workflow_type] || GitBranch
            return (
              <div key={wf.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
                <div className="flex items-start gap-3">
                  <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
                    <Icon size={20} className="text-[var(--av-primary)]" />
                  </div>
                  <div className="flex-1">
                    <div className="flex items-center justify-between">
                      <span className="text-xs bg-[var(--av-surface-2)] px-2 py-0.5 rounded text-[var(--av-text)] capitalize">{wf.workflow_type}</span>
                      <span className={`text-xs px-2 py-0.5 rounded-full ${wf.is_active ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'}`}>{wf.is_active ? 'Active' : 'Inactive'}</span>
                    </div>
                    <h3 className="font-medium mt-1">{wf.name}</h3>
                    {wf.description && <p className="text-sm text-[var(--av-text)] mt-1">{wf.description}</p>}
                  </div>
                </div>
              </div>
            )
          })}
        </div>
      )}
    </div>
  )
}

// Compliance Tab
function ComplianceTab({ businessId }: { businessId?: string }) {
  const [items, setItems] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    requirement: '',
    regulation: '',
    compliance_type: 'other',
    frequency: 'annually',
    due_date: '',
    status: 'pending',
    notes: '',
  })

  useEffect(() => {
    loadItems()
  }, [])

  async function loadItems() {
    setLoading(true)
    const { data } = await supabase.from('compliance_items').select('*').eq('business_id', businessId).order('due_date', { ascending: true })
    setItems(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('compliance_items').insert({
      ...form,
      business_id: businessId,
      due_date: form.due_date || null,
    })
    if (error) { showToast('Could not create the compliance item.', 'error'); return }
    showToast('Compliance item added!', 'success')
    setShowForm(false)
    setForm({ requirement: '', regulation: '', compliance_type: 'other', frequency: 'annually', due_date: '', status: 'pending', notes: '' })
    loadItems()
  }

  const statusColors: Record<string, string> = {
    pending: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    in_progress: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    compliant: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    non_compliant: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Compliance Tracking</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Requirement
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Compliance requirement"
            value={form.requirement}
            onChange={(e) => setForm({ ...form, requirement: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <div className="grid grid-cols-2 gap-3">
            <input
              type="text"
              placeholder="Regulation (e.g. NDPR, FIRS)"
              value={form.regulation}
              onChange={(e) => setForm({ ...form, regulation: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
            <input
              type="date"
              value={form.due_date}
              onChange={(e) => setForm({ ...form, due_date: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <div className="grid grid-cols-2 gap-3">
            <select value={form.compliance_type} onChange={(e) => setForm({ ...form, compliance_type: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="data_protection">Data Protection</option>
              <option value="tax">Tax</option>
              <option value="labor">Labor</option>
              <option value="safety">Safety</option>
              <option value="environmental">Environmental</option>
              <option value="financial">Financial</option>
              <option value="other">Other</option>
            </select>
            <select value={form.frequency} onChange={(e) => setForm({ ...form, frequency: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="one_time">One Time</option>
              <option value="daily">Daily</option>
              <option value="weekly">Weekly</option>
              <option value="monthly">Monthly</option>
              <option value="quarterly">Quarterly</option>
              <option value="annually">Annually</option>
            </select>
          </div>
          <textarea
            placeholder="Notes..."
            value={form.notes}
            onChange={(e) => setForm({ ...form, notes: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={2}
          />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">
            Add Compliance Item
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : items.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Scale size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No compliance items</p>
        </div>
      ) : (
        <div className="space-y-3">
          {items.map((item) => (
            <div key={item.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-start justify-between">
                <div>
                  <div className="flex items-center gap-2 mb-1">
                    <span className="text-xs bg-[var(--av-surface-2)] px-2 py-0.5 rounded text-[var(--av-text)] capitalize">{item.compliance_type}</span>
                    <span className={`text-xs px-2 py-0.5 rounded-full ${statusColors[item.status]}`}>{item.status.replace('_', ' ')}</span>
                    {item.regulation && <span className="text-xs bg-[var(--av-primary-soft)] text-[var(--av-primary)] px-2 py-0.5 rounded">{item.regulation}</span>}
                  </div>
                  <h3 className="font-medium">{item.requirement}</h3>
                  {item.due_date && <p className="text-sm text-[var(--av-text)] mt-1">Due: {formatDate(new Date(item.due_date))}</p>}
                </div>
                <button onClick={async () => {
                  const { error } = await supabase.from('compliance_items').update({ status: 'compliant', reviewed_at: new Date().toISOString() }).eq('id', item.id)
                  if (error) { showToast('Could not update this item. Please try again.', 'error'); return }
                  showToast('Marked as compliant!', 'success')
                  loadItems()
                }} className="text-sm text-[var(--av-success)] hover:underline">Mark Compliant</button>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Documents Tab
function DocumentsTab({ businessId }: { businessId?: string }) {
  const [documents, setDocuments] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const [uploading, setUploading] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    title: '',
    document_type: 'policy',
    description: '',
    version: '1.0',
  })
  const [file, setFile] = useState<File | null>(null)

  useEffect(() => {
    loadDocuments()
  }, [])

  async function loadDocuments() {
    setLoading(true)
    const { data } = await supabase.from('company_documents').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
    setDocuments(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!file) { showToast('Choose a file to upload.', 'error'); return }
    setUploading(true)
    const ext = file.name.split('.').pop()
    const path = `${businessId}/${Date.now()}-${Math.random().toString(36).slice(2)}.${ext}`
    const { error: upErr } = await supabase.storage.from('documents').upload(path, file, { cacheControl: '3600' })
    if (upErr) { showToast('Upload failed.', 'error'); setUploading(false); return }
    // The bucket is private, so a public URL would 404 and would also leak an
    // object path. Store the path and mint a short-lived signed URL on read.
    const { error } = await supabase.from('company_documents').insert({
      title: form.title,
      document_type: form.document_type,
      description: form.description,
      version: form.version,
      file_url: path,
      file_size: file.size,
      mime_type: file.type,
      business_id: businessId,
    })
    setUploading(false)
    if (error) { showToast('Could not save the document record.', 'error'); return }
    showToast('Document uploaded!', 'success')
    setShowForm(false)
    setForm({ title: '', document_type: 'policy', description: '', version: '1.0' })
    setFile(null)
    loadDocuments()
  }

  const typeColors: Record<string, string> = {
    policy: 'bg-[var(--av-danger-soft)]/10 text-[var(--av-danger)]',
    procedure: 'bg-[var(--av-primary-soft)]/10 text-[var(--av-primary)]',
    contract: 'bg-[var(--av-primary-soft)]/10 text-[var(--av-primary)]',
    template: 'bg-[var(--av-warning-soft)]/10 text-[var(--av-warning)]',
    report: 'bg-[var(--av-success-soft)]/10 text-[var(--av-success)]',
    legal: 'bg-[var(--av-surface-2)] text-[var(--av-text)]',
    training: 'bg-[var(--av-success-soft)]/10 text-[var(--av-success)]',
    other: 'bg-[var(--av-surface-2)] text-[var(--av-text)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Company Documents</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Upload Document
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Document Title"
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <textarea
            placeholder="Description..."
            value={form.description}
            onChange={(e) => setForm({ ...form, description: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={2}
          />
          <div className="grid grid-cols-2 gap-3">
            <select value={form.document_type} onChange={(e) => setForm({ ...form, document_type: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
              <option value="policy">Policy</option>
              <option value="procedure">Procedure</option>
              <option value="contract">Contract</option>
              <option value="template">Template</option>
              <option value="report">Report</option>
              <option value="legal">Legal</option>
              <option value="training">Training</option>
              <option value="other">Other</option>
            </select>
            <input
              type="text"
              placeholder="Version"
              value={form.version}
              onChange={(e) => setForm({ ...form, version: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <input
            type="file"
            onChange={(e) => setFile(e.target.files?.[0] || null)}
            className="w-full text-sm"
            required
          />
          <button type="submit" disabled={uploading} className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white disabled:opacity-50">
            {uploading ? 'Uploading...' : 'Upload Document'}
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : documents.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Archive size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No documents uploaded</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {documents.map((doc) => (
            <div key={doc.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-start gap-3">
                <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
                  <ScrollText size={20} className="text-[var(--av-primary)]" />
                </div>
                <div className="flex-1">
                  <div className="flex items-center gap-2 mb-1">
                    <span className={`text-xs px-2 py-0.5 rounded ${typeColors[doc.document_type]}`}>{doc.document_type}</span>
                    <span className={`text-xs px-2 py-0.5 rounded-full ${doc.status === 'active' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'}`}>v{doc.version}</span>
                  </div>
                  <h3 className="font-medium">{doc.title}</h3>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Departments Tab
function DepartmentsTab({ businessId }: { businessId?: string }) {
  const [departments, setDepartments] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    name: '',
    code: '',
    description: '',
    color: '',
  })

  useEffect(() => {
    loadDepartments()
  }, [])

  async function loadDepartments() {
    setLoading(true)
    const { data } = await supabase.from('departments').select('*').eq('business_id', businessId).order('name')
    setDepartments(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('departments').insert({
      ...form,
      business_id: businessId,
    })
    if (error) { showToast('Could not create the department.', 'error'); return }
    showToast('Department added!', 'success')
    setShowForm(false)
    setForm({ name: '', code: '', description: '', color: '' })
    loadDepartments()
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Departments</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Department
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <div className="grid grid-cols-2 gap-3">
            <input
              type="text"
              placeholder="Department Name"
              value={form.name}
              onChange={(e) => setForm({ ...form, name: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
              required
            />
            <input
              type="text"
              placeholder="Code (e.g. ENG)"
              value={form.code}
              onChange={(e) => setForm({ ...form, code: e.target.value })}
              className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <textarea
            placeholder="Description..."
            value={form.description}
            onChange={(e) => setForm({ ...form, description: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={2}
          />
          <div className="flex items-center gap-2 text-sm">
            <label className="text-[var(--av-text)]">Color</label>
            <input
              type="color"
              value={form.color}
              onChange={(e) => setForm({ ...form, color: e.target.value })}
              className="w-8 h-8 rounded border border-[var(--av-border)]"
            />
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">
            Add Department
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : departments.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Building2 size={48} className="mx-auto text-[var(--av-text-muted)] mb-3" />
          <p className="text-[var(--av-text)]">No departments created</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          {departments.map((dept) => (
            <div key={dept.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center gap-3 mb-3">
                <div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ backgroundColor: `${dept.color}20` }}>
                  <Building2 size={20} style={{ color: dept.color }} />
                </div>
                <div>
                  <h3 className="font-medium">{dept.name}</h3>
                  {dept.code && <p className="text-xs text-[var(--av-text)]">{dept.code}</p>}
                </div>
              </div>
              {dept.description && <p className="text-sm text-[var(--av-text)]">{dept.description}</p>}
              <div className="flex items-center gap-4 mt-3 text-sm text-[var(--av-text)]">
                {dept.headcount > 0 && <span>{dept.headcount} staff</span>}
                {dept.budget && <span>{formatCurrency(dept.budget)}</span>}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
