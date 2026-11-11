import { formatCurrency, formatDate, formatNumber, formatTime } from '../lib/format'
import AvenizeState from '../components/AvenizeState'
import { AvenizeSegmentedControl } from '../components/AvenizeSegmentedControl'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useState, useEffect, useRef } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { Avatar } from '../components/ImageComponents'
import {
  Users, Calendar, Clock, Award, FileText, Briefcase,
  Plus, Loader2, Check, X, AlertCircle,
  UserPlus, TrendingUp, Star, Heart, Wallet, Download, GraduationCap, Gift
} from 'lucide-react'

type HRTab = 'overview' | 'employees' | 'leave' | 'attendance' | 'payroll' | 'performance' | 'recruitment' | 'contracts' | 'benefits' | 'training'

export default function HumanResources() {
  const { staff } = useAuth()
  const businessId = staff?.business_id
  const [activeTab, setActiveTab] = useState<HRTab>('overview')
  

  const tabs = [
    { id: 'overview', label: 'Overview', icon: TrendingUp },
    { id: 'employees', label: 'Employees', icon: Users },
    { id: 'leave', label: 'Leave', icon: Calendar },
    { id: 'attendance', label: 'Attendance', icon: Clock },
    { id: 'payroll', label: 'Payroll', icon: Wallet },
    { id: 'performance', label: 'Appraisal', icon: Award },
    { id: 'recruitment', label: 'Recruitment', icon: UserPlus },
    { id: 'contracts', label: 'Contracts', icon: FileText },
    { id: 'benefits', label: 'Benefits', icon: Gift },
    { id: 'training', label: 'Training', icon: GraduationCap },
  ]

  return (
    <div className="pb-20" data-avenize-surface="people" data-avenize-perspective="see-understand-decide-act-learn-improve">
      <AvenizePageHeader title="Human Resources" description="Staff management & HR operations" />

      <AvenizeSegmentedControl label="People and HR sections" items={tabs} value={activeTab} onChange={(value) => setActiveTab(value as HRTab)} className="mb-6" />

      {activeTab === 'overview' && <OverviewTab businessId={businessId} />}
      {activeTab === 'employees' && <EmployeesTab businessId={businessId} staff={staff} />}
      {activeTab === 'leave' && <LeaveTab businessId={businessId} staffId={staff?.id} />}
      {activeTab === 'attendance' && <AttendanceTab businessId={businessId} staffId={staff?.id} />}
      {activeTab === 'payroll' && <PayrollTab businessId={businessId} staffId={staff?.id} />}
      {activeTab === 'performance' && <PerformanceTab businessId={businessId} />}
      {activeTab === 'recruitment' && <RecruitmentTab businessId={businessId} />}
      {activeTab === 'contracts' && <ContractsTab businessId={businessId} />}
      {activeTab === 'benefits' && <BenefitsTab businessId={businessId} staffId={staff?.id} />}
      {activeTab === 'training' && <TrainingTab businessId={businessId} />}
    </div>
  )
}

// Overview Tab
function OverviewTab({ businessId }: { businessId?: string }) {
  const navigate = useNavigate()
  const [stats, setStats] = useState<any>({
    totalStaff: 0,
    onLeave: 0,
    pendingLeave: 0,
    openPositions: 0,
    activeContracts: 0,
  })
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!businessId) {
      setLoadError('Choose a business workspace to view people and HR metrics.')
      setLoading(false)
      return
    }
    void loadStats()
  }, [businessId])

  async function loadStats() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view people and HR metrics.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const today = new Date().toISOString().slice(0, 10)
      const [staffRes, leaveRes, onLeaveRes, recruitmentRes, contractRes] = await Promise.all([
        supabase.from('staff').select('id', { count: 'exact' }).eq('business_id', businessId),
        supabase.from('leave_requests').select('id, staff:staff!inner(business_id)', { count: 'exact' })
          .eq('staff.business_id', businessId).eq('status', 'pending'),
        supabase.from('leave_requests').select('id, staff:staff!inner(business_id)', { count: 'exact' })
          .eq('staff.business_id', businessId).eq('status', 'approved')
          .lte('start_date', today).gte('end_date', today),
        supabase.from('job_postings').select('id', { count: 'exact' }).eq('status', 'open').eq('business_id', businessId),
        supabase.from('staff_contracts').select('id', { count: 'exact' }).eq('business_id', businessId).eq('status', 'active'),
      ])
      const failed = staffRes.error || leaveRes.error || onLeaveRes.error || recruitmentRes.error || contractRes.error
      if (failed) throw failed
      setStats({
        totalStaff: staffRes.count ?? 0,
        pendingLeave: leaveRes.count ?? 0,
        onLeave: onLeaveRes.count ?? 0,
        openPositions: recruitmentRes.count ?? 0,
        activeContracts: contractRes.count ?? 0,
      })
    } catch (err) {
      console.error('People overview could not be loaded:', err)
      setLoadError('One or more HR data sources could not be read. Counts are unavailable until the workspace data can be verified.')
    } finally {
      setLoading(false)
    }
  }

  if (loading) return <AvenizeState kind="loading" title="Preparing people" description="Loading your team and HR workspace." />
  if (loadError) return <AvenizeState kind="error" title="People overview unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadStats() }} />

  const cards = [
    { label: 'Total Staff', value: stats.totalStaff, icon: Users, color: '#111111', bg: 'rgba(17, 17, 17, 0.08)' },
    { label: 'Pending Leave', value: stats.pendingLeave, icon: Calendar, color: '#FBBC05', bg: 'rgba(251, 188, 5, 0.08)' },
    { label: 'On Leave Today', value: stats.onLeave, icon: Calendar, color: '#0EA5E9', bg: 'rgba(14, 165, 233, 0.08)' },
    { label: 'Open Positions', value: stats.openPositions, icon: Briefcase, color: '#34A853', bg: 'rgba(52, 168, 83, 0.08)' },
    { label: 'Active Contracts', value: stats.activeContracts, icon: FileText, color: '#3F3F46', bg: 'rgba(63, 63, 70, 0.08)' },
  ]

  return (
    <div>
      {/* Stats Cards */}
      <div className="grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-5 gap-4 mb-6">
        {cards.map((card) => (
          <div 
            key={card.label} 
            className="av-visual-card av-visual-card--signal rounded-2xl p-5 transition-all hover:-translate-y-0.5"
          >
            <div className="w-12 h-12 rounded-xl flex items-center justify-center mb-4" style={{ backgroundColor: card.bg }}>
              <card.icon size={24} style={{ color: card.color }} />
            </div>
            <div className="text-2xl font-bold mb-1" style={{ color: 'var(--av-text)' }}>{card.value}</div>
            <div className="text-sm" style={{ color: 'var(--av-text-secondary)' }}>{card.label}</div>
          </div>
        ))}
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        {/* Quick Actions */}
        <div className="av-visual-card av-visual-card--action rounded-2xl p-6">
          <h3 className="font-semibold mb-4" style={{ color: 'var(--av-text)' }}>Quick Actions</h3>
          <div className="space-y-2">
            <button
              onClick={() => navigate('/app/leave')}
              className="w-full flex items-center gap-3 p-4 rounded-xl hover:bg-[var(--av-surface)] text-left transition-colors"
            >
              <div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ backgroundColor: 'rgba(251, 188, 5, 0.15)' }}>
                <Calendar size={20} style={{ color: '#FBBC05' }} />
              </div>
              <span style={{ color: 'var(--av-text)' }}>Request Leave</span>
            </button>
            <button
              onClick={() => navigate('/app/attendance')}
              className="w-full flex items-center gap-3 p-4 rounded-xl hover:bg-[var(--av-surface)] text-left transition-colors"
            >
              <div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ backgroundColor: 'rgba(66, 133, 244, 0.15)' }}>
                <Clock size={20} style={{ color: '#111111' }} />
              </div>
              <span style={{ color: 'var(--av-text)' }}>Check In Today</span>
            </button>
            <button
              onClick={() => navigate('/app/appraisals')}
              className="w-full flex items-center gap-3 p-4 rounded-xl hover:bg-[var(--av-surface)] text-left transition-colors"
            >
              <div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ backgroundColor: 'rgba(139, 92, 246, 0.15)' }}>
                <Award size={20} style={{ color: '#3F3F46' }} />
              </div>
              <span style={{ color: 'var(--av-text)' }}>View My Reviews</span>
            </button>
          </div>
        </div>

        {/* Upcoming Events */}
        <div className="av-visual-card av-visual-card--workspace rounded-2xl p-6">
          <h3 className="font-semibold mb-4" style={{ color: 'var(--av-text)' }}>Upcoming</h3>
          <div className="space-y-3">
            <div className="flex items-center gap-3 p-3 bg-[var(--av-warning-soft)] rounded-xl">
              <Calendar size={20} className="text-[var(--av-warning)]" />
              <div>
                <div className="text-sm font-medium">Public Holiday</div>
                <div className="text-xs text-[var(--av-text)]">Tomorrow</div>
              </div>
            </div>
            <div className="flex items-center gap-3 p-3 bg-[var(--av-primary-soft)] rounded-xl">
              <Award size={20} className="text-blue-500" />
              <div>
                <div className="text-sm font-medium">Performance Review</div>
                <div className="text-xs text-[var(--av-text)]">Due in 5 days</div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}

// Leave Tab
function LeaveTab({ businessId, staffId }: { businessId?: string; staffId?: string }) {
  type LeaveTypeOption = { id: string; name: string; days_per_year: number | null }
  const [requests, setRequests] = useState<any[]>([])
  const [leaveTypes, setLeaveTypes] = useState<LeaveTypeOption[]>([])
  const [showForm, setShowForm] = useState(false)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const requestGeneration = useRef(0)
  const currentWorkspace = useRef('')
  currentWorkspace.current = businessId && staffId ? businessId + ':' + staffId : ''
  const { showToast } = useToast()

  const [form, setForm] = useState({
    leave_type_id: '',
    start_date: '',
    end_date: '',
    reason: '',
  })

  useEffect(() => {
    setShowForm(false)
    void loadRequests()
    return () => { requestGeneration.current += 1 }
  }, [businessId, staffId])

  async function loadRequests() {
    const requestedWorkspace = businessId && staffId ? businessId + ':' + staffId : ''
    if (currentWorkspace.current !== requestedWorkspace) return
    const generation = ++requestGeneration.current
    if (!businessId || !staffId) {
      setRequests([])
      setLeaveTypes([])
      setLoadError('Choose an active business workspace to view leave requests.')
      setLoading(false)
      return
    }

    setLoading(true)
    setLoadError(null)
    setRequests([])
    setLeaveTypes([])
    try {
      const [requestResult, typeResult] = await Promise.all([
        supabase.from('leave_requests')
          .select('*')
          .eq('business_id', businessId)
          .eq('staff_id', staffId)
          .order('created_at', { ascending: false }),
        supabase.from('leave_types')
          .select('id, name, days_per_year')
          .eq('business_id', businessId)
          .eq('is_active', true)
          .order('sort_order'),
      ])
      if (requestResult.error) throw requestResult.error
      if (typeResult.error) throw typeResult.error
      if (generation !== requestGeneration.current) return
      const types = typeResult.data || []
      setRequests(requestResult.data || [])
      setLeaveTypes(types)
      setForm(current => ({
        ...current,
        leave_type_id: types.some(type => type.id === current.leave_type_id)
          ? current.leave_type_id
          : types[0]?.id || '',
      }))
    } catch (error) {
      console.error('Leave requests could not be loaded:', error)
      if (generation === requestGeneration.current) {
        setLoadError('Leave requests and leave types could not be loaded. No request has been changed.')
      }
    } finally {
      if (generation === requestGeneration.current) setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !staffId || !form.leave_type_id) {
      showToast('Choose an active business and leave type before submitting.', 'error')
      return
    }
    const start = new Date(form.start_date)
    const end = new Date(form.end_date)
    const days = Math.ceil((end.getTime() - start.getTime()) / (1000 * 60 * 60 * 24)) + 1
    if (!form.start_date || !form.end_date || !Number.isFinite(days) || days <= 0) {
      showToast('Choose a valid leave date range.', 'error')
      return
    }

    setSubmitting(true)
    try {
      const { data, error } = await supabase.rpc('submit_leave_request', {
        p_business_id: businessId,
        p_leave_type_id: form.leave_type_id,
        p_start_date: form.start_date,
        p_end_date: form.end_date,
        p_half_day: false,
        p_half_day_period: null,
        p_reason: form.reason.trim() || null,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.request_id || result.status !== 'pending' || Number(result.total_days) !== days) {
        throw new Error('The server did not confirm the leave request and balance reservation.')
      }
      showToast('Leave request submitted and balance reserved.', 'success')
      setShowForm(false)
      setForm({ leave_type_id: leaveTypes[0]?.id || '', start_date: '', end_date: '', reason: '' })
      await loadRequests()
    } catch (error) {
      console.error('Leave request submission failed:', error)
      showToast(error instanceof Error ? error.message : 'Could not submit the leave request. Please retry.', 'error')
    } finally {
      setSubmitting(false)
    }
  }

  const statusColors: Record<string, string> = {
    pending: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    approved: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    rejected: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
    cancelled: 'bg-[var(--av-surface-2)] text-[var(--av-text-secondary)]',
    escalated: 'bg-[var(--av-info-soft)] text-[var(--av-info)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4 gap-3">
        <h2 className="font-medium">My Leave Requests</h2>
        <button
          type="button"
          onClick={() => setShowForm(!showForm)}
          disabled={!businessId || !staffId || leaveTypes.length === 0 || !!loadError}
          className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm disabled:opacity-50 disabled:cursor-not-allowed"
        >
          <Plus size={16} /> Request Leave
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <div>
            <label className="block text-sm font-medium mb-1">Leave Type</label>
            <select
              value={form.leave_type_id}
              onChange={(e) => setForm({ ...form, leave_type_id: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
              required
            >
              {leaveTypes.map(type => (
                <option key={type.id} value={type.id}>
                  {type.name} ({type.days_per_year == null ? 'No annual cap' : String(type.days_per_year) + ' days/year'})
                </option>
              ))}
            </select>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="block text-sm font-medium mb-1">Start Date</label>
              <input
                type="date"
                value={form.start_date}
                onChange={(e) => setForm({ ...form, start_date: e.target.value })}
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                required
              />
            </div>
            <div>
              <label className="block text-sm font-medium mb-1">End Date</label>
              <input
                type="date"
                value={form.end_date}
                min={form.start_date || undefined}
                onChange={(e) => setForm({ ...form, end_date: e.target.value })}
                className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                required
              />
            </div>
          </div>
          <div>
            <label className="block text-sm font-medium mb-1">Reason (optional)</label>
            <textarea
              value={form.reason}
              onChange={(e) => setForm({ ...form, reason: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
              rows={3}
              maxLength={1000}
              placeholder="Brief reason for leave..."
            />
          </div>
          <button type="submit" disabled={submitting || !form.leave_type_id || !form.start_date || !form.end_date} className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] disabled:opacity-50">
            {submitting ? 'Submitting…' : 'Submit Request'}
          </button>
        </form>
      )}

      {loading ? (
        <AvenizeState kind="loading" title="Loading leave requests" description="Checking your requests and the active leave types." />
      ) : loadError ? (
        <AvenizeState kind="error" title="Leave workspace unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadRequests() }} />
      ) : leaveTypes.length === 0 ? (
        <AvenizeState kind="empty" title="No active leave types" description="Ask a business administrator to configure an active leave type before requesting leave." />
      ) : requests.length === 0 ? (
        <AvenizeState kind="empty" title="No leave requests yet" description="Your submitted leave requests and their decisions will appear here." />
      ) : (
        <div className="space-y-3">
          {requests.map((req) => (
            <div key={req.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between gap-3">
                <div>
                  <span className="font-medium">{leaveTypes.find(type => type.id === req.leave_type_id)?.name || 'Leave'}</span>
                  <p className="text-sm text-[var(--av-text)]">
                    {formatDate(req.start_date)} - {formatDate(req.end_date)}
                  </p>
                  <p className="text-sm text-[var(--av-text)]">{req.total_days} day(s)</p>
                </div>
                <span className={'text-xs px-3 py-1 rounded-full ' + (statusColors[req.status] || statusColors.pending)}>
                  {req.status}
                </span>
              </div>
              {req.reason && <p className="text-sm text-[var(--av-text)] mt-2">{req.reason}</p>}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Attendance Tab
function AttendanceTab({ businessId, staffId }: { businessId?: string; staffId?: string }) {
  const [records, setRecords] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [checkingIn, setCheckingIn] = useState(false)
  const { showToast } = useToast()

  useEffect(() => {
    loadRecords()
  }, [])

  async function loadRecords() {
    setLoading(true)
    
    const { data } = await supabase
      .from('attendance_records')
      .select('*')
      .eq('staff_id', staffId)
      .order('date', { ascending: false })
      .limit(30)
    setRecords(data || [])
    setLoading(false)
  }

  async function handleCheckIn() {
    setCheckingIn(true)
    const now = new Date()
    const today = now.toISOString().split('T')[0]
    const time = now.toTimeString().split(' ')[0]

    const { error } = await supabase.from('attendance_records').insert({
      business_id: businessId,
      staff_id: staffId,
      date: today,
      check_in: time,
      status: 'present',
    })
    if (error) { showToast('Could not save: ' + error.message, 'error'); return }
    showToast('Checked in successfully!', 'success')
    loadRecords()
    setCheckingIn(false)
  }

  async function handleCheckOut() {
    const now = new Date()
    const today = new Date().toISOString().split('T')[0]
    const time = now.toTimeString().split(' ')[0]

    const todayRecord = records.find(r => r.date === today)
    if (todayRecord) {
      const { error } = await supabase.from('attendance_records').update({ check_out: time }).eq('id', todayRecord.id)
      if (error) { showToast('Could not save: ' + error.message, 'error'); return }
      showToast('Checked out successfully!', 'success')
      loadRecords()
    }
  }

  const todayRecord = records[0]
  const isCheckedIn = todayRecord?.date === new Date().toISOString().split('T')[0]
  const isCheckedOut = isCheckedIn && todayRecord?.check_out

  return (
    <div>
      {/* Quick Check In/Out */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-6 mb-6">
        <div className="text-center">
          <div className="text-4xl font-bold mb-2">{formatTime(new Date())}</div>
          <div className="text-[var(--av-text)] mb-4">{formatDate(new Date(), { weekday: 'long', month: 'long', day: 'numeric' })}</div>
          {!isCheckedIn ? (
            <button
              onClick={handleCheckIn}
              disabled={checkingIn}
              className="px-8 py-3 rounded-xl bg-[var(--av-primary)] text-white font-medium disabled:opacity-50"
            >
              {checkingIn ? 'Checking in...' : 'Check In'}
            </button>
          ) : !isCheckedOut ? (
            <button
              onClick={handleCheckOut}
              className="px-8 py-3 rounded-xl bg-[var(--av-danger-soft)]0 text-white font-medium"
            >
              Check Out
            </button>
          ) : (
            <div className="inline-flex items-center gap-2 px-4 py-2 bg-[var(--av-success-soft)] text-[var(--av-success)] rounded-full">
              <Check size={16} /> Done for today
            </div>
          )}
        </div>
      </div>

      {/* Today's Status */}
      {todayRecord && (
        <div className="grid grid-cols-3 gap-4 mb-6">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4 text-center">
            <div className="text-sm text-[var(--av-text)]">Check In</div>
            <div className="text-lg font-semibold">{todayRecord.check_in || '--:--'}</div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4 text-center">
            <div className="text-sm text-[var(--av-text)]">Check Out</div>
            <div className="text-lg font-semibold">{todayRecord.check_out || '--:--'}</div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4 text-center">
            <div className="text-sm text-[var(--av-text)]">Status</div>
            <div className={`text-lg font-semibold capitalize ${
              todayRecord.status === 'present' ? 'text-[var(--av-success)]' :
              todayRecord.status === 'late' ? 'text-[var(--av-warning)]' :
              todayRecord.status === 'absent' ? 'text-[var(--av-danger)]' : 'text-[var(--av-text-muted)]'
            }`}>{todayRecord.status}</div>
          </div>
        </div>
      )}

      {/* Recent Records */}
      <h3 className="font-medium mb-3">Recent Attendance</h3>
      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : (
        <div className="space-y-2">
          {records.slice(0, 14).map((record) => (
            <div key={record.id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-3 flex items-center justify-between">
              <div className="flex items-center gap-3">
                <Calendar size={16} className="text-[var(--av-text)]" />
                <span className="text-sm font-medium">{formatDate(record.date, { weekday: 'short', month: 'short', day: 'numeric' })}</span>
              </div>
              <div className="flex items-center gap-4 text-sm text-[var(--av-text)]">
                <span>In: {record.check_in || '--'}</span>
                <span>Out: {record.check_out || '--'}</span>
                <span className={`capitalize ${
                  record.status === 'present' ? 'text-[var(--av-success)]' :
                  record.status === 'late' ? 'text-[var(--av-warning)]' : 'text-[var(--av-danger)]'
                }`}>{record.status}</span>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Performance Tab
function PerformanceTab(_props: { businessId?: string }) {
  const [reviews, setReviews] = useState<any[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    loadReviews()
  }, [])

  async function loadReviews() {
    setLoading(true)
    const { data } = await supabase.from('performance_reviews').select('*').order('created_at', { ascending: false })
    setReviews(data || [])
    setLoading(false)
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">My Performance Reviews</h2>
      </div>

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : reviews.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Award size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No performance reviews yet</p>
        </div>
      ) : (
        <div className="space-y-4">
          {reviews.map((review) => (
            <div key={review.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between mb-3">
                <span className="font-medium">{review.review_period || 'Review'}</span>
                <div className="flex items-center gap-1">
                  {[1, 2, 3, 4, 5].map((n) => (
                    <Star key={n} size={16} className={n <= (review.rating_overall || 0) ? 'text-amber-400 fill-amber-400' : 'text-white'} />
                  ))}
                </div>
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-3">
                <div className="bg-[var(--av-surface-2)] rounded-lg p-2">
                  <div className="text-xs text-[var(--av-text)]">Quality</div>
                  <div className="font-medium">{review.rating_quality || 0}/5</div>
                </div>
                <div className="bg-[var(--av-surface-2)] rounded-lg p-2">
                  <div className="text-xs text-[var(--av-text)]">Productivity</div>
                  <div className="font-medium">{review.rating_productivity || 0}/5</div>
                </div>
                <div className="bg-[var(--av-surface-2)] rounded-lg p-2">
                  <div className="text-xs text-[var(--av-text)]">Communication</div>
                  <div className="font-medium">{review.rating_communication || 0}/5</div>
                </div>
                <div className="bg-[var(--av-surface-2)] rounded-lg p-2">
                  <div className="text-xs text-[var(--av-text)]">Teamwork</div>
                  <div className="font-medium">{review.rating_teamwork || 0}/5</div>
                </div>
              </div>
              {review.strengths && (
                <div className="mb-2">
                  <div className="text-xs text-[var(--av-text)] mb-1">Strengths</div>
                  <p className="text-sm text-[var(--av-text)]/70">{review.strengths}</p>
                </div>
              )}
              {review.improvements && (
                <div>
                  <div className="text-xs text-[var(--av-text)] mb-1">Areas for Improvement</div>
                  <p className="text-sm text-[var(--av-text)]/70">{review.improvements}</p>
                </div>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Recruitment Tab
function RecruitmentTab({ businessId }: { businessId?: string }) {
  const [jobs, setJobs] = useState<any[]>([])
  const [applications, setApplications] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [showJobForm, setShowJobForm] = useState(false)
  const { showToast } = useToast()

  const [jobForm, setJobForm] = useState({
    title: '',
    department: '',
    location: '',
    employment_type: 'full_time',
    description: '',
    salary_range: '',
  })

  useEffect(() => {
    loadData()
  }, [])

  async function loadData() {
    setLoading(true)
    const [jobsRes, appsRes] = await Promise.all([
      supabase.from('job_postings').select('*').eq('business_id', businessId).order('created_at', { ascending: false }),
      supabase.from('job_applications').select('*, job_postings(title)').order('created_at', { ascending: false }),
    ])
    setJobs(jobsRes.data || [])
    setApplications(appsRes.data || [])
    setLoading(false)
  }

  async function handleCreateJob(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('job_postings').insert({ ...jobForm, business_id: businessId })
    if (error) { showToast('Could not save: ' + error.message, 'error'); return }
    showToast('Job posting created!', 'success')
    setShowJobForm(false)
    setJobForm({ title: '', department: '', location: '', employment_type: 'full_time', description: '', salary_range: '' })
    loadData()
  }

  const statusColors: Record<string, string> = {
    new: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    screening: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    interview: 'bg-[var(--av-surface-2)] text-[var(--av-text)]',
    offer: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    hired: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    rejected: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Open Positions ({jobs.filter(j => j.status === 'open').length})</h2>
        <button
          onClick={() => setShowJobForm(!showJobForm)}
          className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary, #111111)] text-white text-sm"
        >
          <Plus size={16} /> Post Job
        </button>
      </div>

      {showJobForm && (
        <form onSubmit={handleCreateJob} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Job Title"
            value={jobForm.title}
            onChange={(e) => setJobForm({ ...jobForm, title: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <div className="grid grid-cols-2 gap-3">
            <input
              type="text"
              placeholder="Department"
              value={jobForm.department}
              onChange={(e) => setJobForm({ ...jobForm, department: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
            <input
              type="text"
              placeholder="Location"
              value={jobForm.location}
              onChange={(e) => setJobForm({ ...jobForm, location: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <select
            value={jobForm.employment_type}
            onChange={(e) => setJobForm({ ...jobForm, employment_type: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
          >
            <option value="full_time">Full Time</option>
            <option value="part_time">Part Time</option>
            <option value="contract">Contract</option>
            <option value="internship">Internship</option>
          </select>
          <textarea
            placeholder="Job Description"
            value={jobForm.description}
            onChange={(e) => setJobForm({ ...jobForm, description: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            rows={3}
          />
          <input
            type="text"
            placeholder="Salary Range (e.g. ₦200,000 - ₦400,000)"
            value={jobForm.salary_range}
            onChange={(e) => setJobForm({ ...jobForm, salary_range: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
          />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary, #111111)] text-white">
            Publish Job
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : (
        <div className="space-y-3">
          {jobs.map((job) => (
            <div key={job.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between">
                <div>
                  <h3 className="font-medium">{job.title}</h3>
                  <p className="text-sm text-[var(--av-text)]">
                    {job.department && `${job.department} • `}{job.location}
                  </p>
                </div>
                <span className={`text-xs px-3 py-1 rounded-full ${job.status === 'open' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'}`}>
                  {job.status}
                </span>
              </div>
              {job.salary_range && <p className="text-sm text-[var(--av-success)] mt-2">{job.salary_range}</p>}
            </div>
          ))}

          {applications.length > 0 && (
            <>
              <h3 className="font-medium mt-6 mb-3">Recent Applications ({applications.length})</h3>
              {applications.map((app) => (
                <div key={app.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
                  <div className="flex items-center justify-between">
                    <div>
                      <h4 className="font-medium">{app.full_name}</h4>
                      <p className="text-sm text-[var(--av-text)]">{app.job_postings?.title || 'Position'}</p>
                    </div>
                    <span className={`text-xs px-3 py-1 rounded-full ${statusColors[app.status]}`}>
                      {app.status}
                    </span>
                  </div>
                  <div className="flex items-center gap-4 mt-2 text-sm text-[var(--av-text)]">
                    {app.email && <span>{app.email}</span>}
                    {app.phone && <span>{app.phone}</span>}
                  </div>
                </div>
              ))}
            </>
          )}
        </div>
      )}
    </div>
  )
}

// Contracts Tab
function ContractsTab(_props: { businessId?: string }) {
  const [contracts, setContracts] = useState<any[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    loadContracts()
  }, [])

  async function loadContracts() {
    setLoading(true)
    const { data } = await supabase.from('staff_contracts').select('*').order('created_at', { ascending: false })
    setContracts(data || [])
    setLoading(false)
  }

  const typeColors: Record<string, string> = {
    permanent: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    contract: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    internship: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    casual: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]',
  }

  return (
    <div>
      <h2 className="font-medium mb-4">My Contracts</h2>

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : contracts.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <FileText size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No contracts found</p>
        </div>
      ) : (
        <div className="space-y-3">
          {contracts.map((contract) => (
            <div key={contract.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between">
                <div>
                  <span className={`text-xs px-2 py-0.5 rounded-full ${typeColors[contract.contract_type]}`}>
                    {contract.contract_type}
                  </span>
                  <p className="font-medium mt-2">
                    {formatDate(contract.start_date)} - {contract.end_date ? formatDate(contract.end_date) : 'Ongoing'}
                  </p>
                </div>
                {contract.salary_amount && (
                  <div className="text-right">
                    <div className="text-sm text-[var(--av-text)]">Salary</div>
                    <div className="font-semibold">{formatCurrency(contract.salary_amount)}/{contract.salary_frequency}</div>
                  </div>
                )}
              </div>
              <div className="mt-2 flex items-center gap-4 text-sm text-[var(--av-text)]">
                <span>Probation: {contract.probation_months} months</span>
                <span>Notice: {contract.notice_period_days} days</span>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Employees Tab
function EmployeesTab({ businessId }: { businessId?: string; staff?: any }) {
  const [employees, setEmployees] = useState<any[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    loadEmployees()
  }, [])

  async function loadEmployees() {
    setLoading(true)
    const { data } = await supabase
      .from('staff')
      .select('*')
      .eq('business_id', businessId)
      .order('created_at', { ascending: false })
    setEmployees(data || [])
    setLoading(false)
  }

  const departmentStats = employees.reduce((acc: any, emp) => {
    const dept = emp.department || 'Unassigned'
    acc[dept] = (acc[dept] || 0) + 1
    return acc
  }, {})

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">All Employees ({employees.length})</h2>
      </div>

      {/* Department Distribution */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-6">
        {Object.entries(departmentStats).map(([dept, count]) => (
          <div key={dept} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-3">
            <div className="text-xs text-[var(--av-text)]">{dept}</div>
            <div className="text-xl font-semibold">{count as number}</div>
          </div>
        ))}
      </div>

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : employees.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Users size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No employees found</p>
        </div>
      ) : (
        <div className="space-y-3">
          {employees.map((emp) => (
            <div key={emp.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center gap-3">
                <Avatar name={emp.full_name || emp.name || 'Staff'} src={emp.avatar_url} size={48} />
                <div className="flex-1">
                  <div className="font-medium">{emp.full_name || emp.name}</div>
                  <div className="text-sm text-[var(--av-text)]">{emp.department || 'No department'} • {emp.role}</div>
                </div>
                <div className="text-right">
                  <div className="text-sm font-medium">{emp.email}</div>
                  {emp.phone && <div className="text-xs text-[var(--av-text)]">{emp.phone}</div>}
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Payroll Tab
/**
 * payroll_records stores the authoritative totals in real columns and the
 * per-line detail in a free-form `details` JSONB. Only the keys this list
 * recognises are rendered, so an older or partial shape shows fewer lines
 * instead of inventing a figure.
 */
const PAYSLIP_DETAIL_LABELS: Array<[string, string]> = [
  ['basic_salary', 'Basic Salary'],
  ['allowances', 'Allowances'],
  ['housing_allowance', 'Housing Allowance'],
  ['transport_allowance', 'Transport Allowance'],
  ['other_allowances', 'Other Allowances'],
  ['bonuses', 'Bonus'],
  ['paye', 'PAYE Tax'],
  ['pension', 'Pension'],
  ['nhf', 'NHF'],
  ['nsitf', 'NSITF'],
  ['other_deductions', 'Other Deductions'],
]

const PAYSLIP_DEDUCTION_KEYS = new Set(['paye', 'pension', 'nhf', 'nsitf', 'other_deductions'])

function payslipBreakdown(details: unknown): Array<[string, number]> {
  if (!details || typeof details !== 'object') return []
  const source = details as Record<string, unknown>
  return PAYSLIP_DETAIL_LABELS.flatMap(([key, label]) => {
    const amount = Number(source[key])
    if (!Number.isFinite(amount) || amount === 0) return []
    return [[label, PAYSLIP_DEDUCTION_KEYS.has(key) ? -amount : amount] as [string, number]]
  })
}

function PayrollTab({ businessId, staffId }: { businessId?: string; staffId?: string }) {
  const { showToast } = useToast()
  const [payslips, setPayslips] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [selectedPayslip, setSelectedPayslip] = useState<any>(null)
  const [downloadingPayslip, setDownloadingPayslip] = useState(false)
  const { staff } = useAuth()

  useEffect(() => {
    loadPayslips()
  }, [])

  async function loadPayslips() {
    setLoading(true)
    const { data } = await supabase
      .from('payroll_records')
      .select('*')
      .eq('staff_id', staffId)
      .order('pay_period', { ascending: false })
    setPayslips(data || [])
    setLoading(false)
  }

  async function downloadPayslip() {
    if (!selectedPayslip) return
    setDownloadingPayslip(true)
    try {
      const { generatePayslipPDF } = await import('../lib/PDFGenerator')
      await generatePayslipPDF({
        employee_name: staff?.full_name || staff?.name || 'Employee',
        pay_period: selectedPayslip.pay_period,
        gross_pay: Number(selectedPayslip.gross_pay) || 0,
        deductions: Number(selectedPayslip.deductions) || 0,
        net_pay: Number(selectedPayslip.net_pay) || 0,
        status: selectedPayslip.status,
        paid_at: selectedPayslip.paid_at,
        details: selectedPayslip.details,
        business_id: businessId ?? staff?.business_id,
      })
    } catch (error) {
      console.error('Payslip PDF generation failed:', error)
      showToast('Could not generate the payslip PDF. Please try again.', 'error')
    } finally {
      setDownloadingPayslip(false)
    }
  }


  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">My Payslips</h2>
      </div>

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : payslips.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Wallet size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No payslips available</p>
          <p className="text-sm text-[var(--av-text)] mt-1">Payslips will appear after payroll processing</p>
        </div>
      ) : (
        <div className="space-y-3">
          {payslips.map((payslip) => (
            <div 
              key={payslip.id} 
              className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 cursor-pointer hover:bg-[var(--av-surface-2)]"
              onClick={() => setSelectedPayslip(payslip)}
            >
              <div className="flex items-center justify-between">
                <div>
                  <div className="font-medium">{formatDate(payslip.pay_period, { month: 'long', year: 'numeric' })}</div>
                  <div className="text-sm text-[var(--av-text)]">
                    Basic: {formatCurrency(payslip.basic_salary)} • Net: {formatCurrency(payslip.net_pay)}
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <span className={`text-xs px-3 py-1 rounded-full ${
                    payslip.status === 'paid' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]'
                  }`}>
                    {payslip.status}
                  </span>
                  <Download size={16} className="text-[var(--av-text)]" />
                </div>
              </div>
            </div>
          ))}
        </div>
      )}

      {/* Payslip Detail Modal */}
      {selectedPayslip && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg max-h-[80vh] overflow-auto">
            <div className="p-4 border-b border-[var(--av-border)] flex items-center justify-between">
              <h3 className="font-semibold">Payslip - {formatDate(selectedPayslip.pay_period, { month: 'long', year: 'numeric' })}</h3>
              <button onClick={() => setSelectedPayslip(null)} className="p-1 hover:bg-[var(--av-surface-2)] rounded">
                <X size={20} />
              </button>
            </div>
            <div className="p-4 space-y-4">
              {payslipBreakdown(selectedPayslip.details).length > 0 ? (
                <div>
                  <h4 className="text-sm font-medium text-[var(--av-text)] mb-2">BREAKDOWN</h4>
                  <div className="space-y-2">
                    {payslipBreakdown(selectedPayslip.details).map(([label, value]) => (
                      <div key={label} className="flex justify-between">
                        <span>{label}</span>
                        <span className={value < 0 ? 'text-[var(--av-danger)]' : undefined}>
                          {formatCurrency(value)}
                        </span>
                      </div>
                    ))}
                  </div>
                </div>
              ) : (
                <p className="text-sm text-[var(--av-text)]">
                  No line-item breakdown was recorded for this period.
                </p>
              )}

              <div className="space-y-2 border-t border-[var(--av-border)] pt-3">
                <div className="flex justify-between font-semibold">
                  <span>Gross Pay</span>
                  <span>{formatCurrency(selectedPayslip.gross_pay)}</span>
                </div>
                <div className="flex justify-between font-semibold">
                  <span>Total Deductions</span>
                  <span className="text-[var(--av-danger)]">-{formatCurrency(selectedPayslip.deductions)}</span>
                </div>
              </div>

              {/* Net Pay */}
              <div className="bg-[var(--av-success-soft)] rounded-xl p-4">
                <div className="flex justify-between items-center">
                  <span className="font-semibold">NET PAY</span>
                  <span className="text-2xl font-bold text-[var(--av-success)]">{formatCurrency(selectedPayslip.net_pay)}</span>
                </div>
              </div>

              {/* Download Button */}
              <button
                onClick={downloadPayslip}
                disabled={downloadingPayslip}
                className="w-full flex items-center justify-center gap-2 py-3 rounded-xl bg-[var(--av-primary)] text-white font-medium disabled:opacity-50"
              >
                <Download size={18} />
                {downloadingPayslip ? 'Preparing…' : 'Download Payslip PDF'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

// Benefits Tab
function BenefitsTab({ staffId }: { businessId?: string; staffId?: string }) {
  const [benefits, setBenefits] = useState<any[]>([])
  const [,setLoading] = useState(true)

  const defaultBenefits = [
    { id: 'health', name: 'Health Insurance', provider: 'National Health Insurance', status: 'active', coverage: 'Family Coverage' },
    { id: 'pension', name: 'Pension Scheme', provider: 'PENCOM Compliant', status: 'active', coverage: '8% Employee + 10% Employer' },
    { id: 'transport', name: 'Transport Allowance', provider: 'Monthly Stipend', status: 'active', coverage: '₦15,000/month' },
    { id: 'communication', name: 'Communication Allowance', provider: 'Monthly Stipend', status: 'active', coverage: '₦5,000/month' },
  ]

  useEffect(() => {
    loadBenefits()
  }, [])

  async function loadBenefits() {
    setLoading(true)
    const { data } = await supabase.from('staff_benefits').select('*').eq('staff_id', staffId)
    setBenefits(data?.length ? data : defaultBenefits)
    setLoading(false)
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Employee Benefits</h2>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {benefits.map((benefit) => (
          <div key={benefit.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
            <div className="flex items-center gap-3 mb-3">
              <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${
                benefit.id === 'health' ? 'bg-red-100 text-[var(--av-danger)]' :
                benefit.id === 'pension' ? 'bg-blue-100 text-blue-500' :
                'bg-green-100 text-[var(--av-success)]'
              }`}>
                {benefit.id === 'health' ? <Heart size={20} /> :
                 benefit.id === 'pension' ? <Wallet size={20} /> :
                 <Gift size={20} />}
              </div>
              <div>
                <div className="font-medium">{benefit.name}</div>
                <div className="text-xs text-[var(--av-text)]">{benefit.provider}</div>
              </div>
            </div>
            <div className="flex items-center justify-between">
              <span className={`text-xs px-2 py-0.5 rounded-full ${benefit.status === 'active' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'}`}>
                {benefit.status}
              </span>
              <span className="text-sm font-medium">{benefit.coverage}</span>
            </div>
          </div>
        ))}
      </div>

      <div className="mt-6 bg-[var(--av-warning-soft)] rounded-2xl p-4">
        <div className="flex items-center gap-2 text-[var(--av-warning)]">
          <AlertCircle size={20} />
          <span className="font-medium">Benefits Enrollment</span>
        </div>
        <p className="text-sm text-[var(--av-warning)] mt-2">
          Contact HR to enroll in additional benefit schemes or make changes to your existing coverage.
        </p>
      </div>
    </div>
  )
}

// Training Tab
function TrainingTab(_props: { businessId?: string }) {
  const [trainings, setTrainings] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const { showToast } = useToast()
  const [showForm, setShowForm] = useState(false)
  const [form, setForm] = useState({
    title: '',
    type: 'internal',
    provider: '',
    start_date: '',
    end_date: '',
    status: 'completed',
    certificate: '',
  })

  useEffect(() => {
    loadTrainings()
  }, [])

  async function loadTrainings() {
    setLoading(true)
    const { data } = await supabase.from('training_records').select('*').order('created_at', { ascending: false })
    setTrainings(data || [])
    setLoading(false)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    const { error } = await supabase.from('training_records').insert(form)
    if (error) { showToast('Could not save: ' + error.message, 'error'); return }
    showToast('Training record added!', 'success')
    setShowForm(false)
    loadTrainings()
  }

  const typeColors: Record<string, string> = {
    internal: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    external: 'bg-[var(--av-surface-2)] text-[var(--av-text)]',
    certification: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    workshop: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  }

  return (
    <div>
      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Training & Development</h2>
        <button
          onClick={() => setShowForm(!showForm)}
          className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary, #111111)] text-white text-sm"
        >
          <Plus size={16} /> Add Training
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input
            type="text"
            placeholder="Training Title"
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            required
          />
          <div className="grid grid-cols-2 gap-3">
            <select
              value={form.type}
              onChange={(e) => setForm({ ...form, type: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            >
              <option value="internal">Internal Training</option>
              <option value="external">External Course</option>
              <option value="certification">Certification</option>
              <option value="workshop">Workshop</option>
            </select>
            <select
              value={form.status}
              onChange={(e) => setForm({ ...form, status: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            >
              <option value="completed">Completed</option>
              <option value="in_progress">In Progress</option>
              <option value="scheduled">Scheduled</option>
            </select>
          </div>
          <input
            type="text"
            placeholder="Provider/Organizer"
            value={form.provider}
            onChange={(e) => setForm({ ...form, provider: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
          />
          <div className="grid grid-cols-2 gap-3">
            <input
              type="date"
              value={form.start_date}
              onChange={(e) => setForm({ ...form, start_date: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
            <input
              type="date"
              value={form.end_date}
              onChange={(e) => setForm({ ...form, end_date: e.target.value })}
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
            />
          </div>
          <input
            type="text"
            placeholder="Certificate (if obtained)"
            value={form.certificate}
            onChange={(e) => setForm({ ...form, certificate: e.target.value })}
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
          />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary, #111111)] text-white">
            Save Training
          </button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : trainings.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <GraduationCap size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No training records</p>
          <p className="text-sm text-[var(--av-text)] mt-1">Add your completed trainings and certifications</p>
        </div>
      ) : (
        <div className="space-y-3">
          {trainings.map((training) => (
            <div key={training.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between mb-2">
                <div className="flex items-center gap-3">
                  <GraduationCap size={20} className="text-[var(--av-text)]" />
                  <div>
                    <div className="font-medium">{training.title}</div>
                    <div className="text-sm text-[var(--av-text)]">{training.provider}</div>
                  </div>
                </div>
                <span className={`text-xs px-2 py-0.5 rounded-full ${typeColors[training.type]}`}>
                  {training.type}
                </span>
              </div>
              <div className="flex items-center justify-between mt-2">
                <span className="text-xs text-[var(--av-text)]">
                  {training.start_date && formatDate(training.start_date)}
                  {training.end_date && ` - ${formatDate(training.end_date)}`}
                </span>
                {training.certificate && (
                  <span className="text-xs px-2 py-0.5 rounded-full bg-[var(--av-success-soft)] text-[var(--av-success)]">
                    ✓ {training.certificate}
                  </span>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
