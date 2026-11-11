import { formatCurrency as formatCurrencyLocale, formatDate } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
// ============================================
// PROJECTS PAGE - NIGERIAN CONSTRUCTION/REAL ESTATE/MANUFACTURING
// Based on client spec: Three-Thing Philosophy
// ============================================

import { useState, useEffect, useCallback, useRef } from 'react'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { useToast } from '../components/Toast'
import {
  Plus, Search, MapPin, Clock,
  Wrench,
  Phone, Trash2, Settings, X
} from 'lucide-react'
import { Link } from 'react-router-dom'
import AvenizeState from '../components/AvenizeState'

// Nigerian Construction Pipeline
type PipelineStage = 
  | 'enquiry' 
  | 'quoted' 
  | 'approved' 
  | 'materials_allocated' 
  | 'in_progress' 
  | 'inspection' 
  | 'completed' 
  | 'invoiced' 
  | 'paid'

interface Job {
  id: string
  job_number: string
  title: string
  client_name: string
  client_phone: string
  client_email?: string
  type: string // References job_types.id
  stage: PipelineStage
  value: number // In Naira
  location?: string
  gps_lat?: number
  gps_lng?: number
  start_date?: string
  end_date?: string
  materials?: JobMaterial[]
  labor?: LaborEntry[]
  milestones?: Milestone[]
  communications?: Communication[]
  variations?: Variation[]
  created_at: string
  staff_id: string
  business_id: string
}

interface JobMaterial {
  id: string
  name: string
  quantity: number
  unit: string // sheets, liters, kg, bags, gallons
  allocated: number
  used: number
  cost: number
}

interface LaborEntry {
  id: string
  name: string
  role: string
  hours: number
  rate: number
}

interface Milestone {
  id: string
  title: string
  date: string
  status: 'pending' | 'completed' | 'overdue'
  notes?: string
  photos?: string[]
}

interface Communication {
  id: string
  date: string
  type: 'call' | 'whatsapp' | 'email' | 'sms'
  summary: string
  follow_up?: string
}

interface Variation {
  id: string
  description: string
  amount: number
  approved: boolean
  date: string
}

const PIPELINE_STAGES: { key: PipelineStage; label: string; color: string }[] = [
  { key: 'enquiry', label: 'Enquiry', color: 'blue' },
  { key: 'quoted', label: 'Quoted', color: 'yellow' },
  { key: 'approved', label: 'Approved', color: 'blue' },
  { key: 'materials_allocated', label: 'Materials Ready', color: 'indigo' },
  { key: 'in_progress', label: 'In Progress', color: 'neutral' },
  { key: 'inspection', label: 'Inspection', color: 'orange' },
  { key: 'completed', label: 'Completed', color: 'green' },
  { key: 'invoiced', label: 'Invoiced', color: 'cyan' },
  { key: 'paid', label: 'Paid', color: 'emerald' },
]

// Fallback labels for when job_types table doesn't have data yet
const JOB_TYPE_FALLBACK: Record<string, string> = {
  general: 'General',
  restoration: 'Restoration',
  real_estate: 'Real Estate',
  paint_production: 'Paint Production',
}

const formatCurrency = (amount: number) => formatCurrencyLocale(amount,'NGN')

export default function ProjectsNigeria() {
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const businessId = activeBusinessId ?? null
  const activeBusinessRef = useRef(businessId)
  activeBusinessRef.current = businessId
  const loadRequestId = useRef(0)
  const jobTypesRequestId = useRef(0)
  const [activeStaffId, setActiveStaffId] = useState<string | null>(null)
  const [staffContextLoading, setStaffContextLoading] = useState(false)
  const [staffContextError, setStaffContextError] = useState<string | null>(null)
  const { showToast } = useToast()
  
  const [jobs, setJobs] = useState<Job[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [searchQuery, setSearchQuery] = useState('')
  const [typeFilter, setTypeFilter] = useState<string | 'all'>('all')
  const [jobTypes, setJobTypes] = useState<{ id: string; label: string; color: string }[]>([])
  const [stageFilter, setStageFilter] = useState<PipelineStage | 'all'>('all')
  const [showNewJob, setShowNewJob] = useState(false)
  const [selectedJob, setSelectedJob] = useState<Job | null>(null)
  
  // New job form
  const [newJob, setNewJob] = useState({
    title: '',
    client_name: '',
    client_phone: '',
    client_email: '',
    type: 'general', // Will be UUID from job_types table once created
    location: '',
    estimated_value: 0,
    start_date: '',
    end_date: '',
  })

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
          console.error('Project staff profile lookup failed:', error)
          setActiveStaffId(null)
          setStaffContextError('Your employee profile could not be verified. You can still view projects, but creating a job is paused until this check succeeds.')
        } else {
          setActiveStaffId(data?.id ?? null)
        }
        setStaffContextLoading(false)
      }, (error: unknown) => {
        if (cancelled) return
        console.error('Project staff profile lookup failed:', error)
        setActiveStaffId(null)
        setStaffContextError('Your employee profile could not be verified. You can still view projects, but creating a job is paused until this check succeeds.')
        setStaffContextLoading(false)
      })
    return () => { cancelled = true }
  }, [businessId, staff?.user_id])

  // Load job types from database (configurable per business)
  const loadJobTypes = useCallback(async () => {
    const targetBusinessId = businessId
    const requestId = ++jobTypesRequestId.current
    if (!targetBusinessId) { setJobTypes([]); return }

    try {
      const { data, error } = await supabase
        .from('job_types')
        .select('id, label, color')
        .eq('business_id', targetBusinessId)
        .eq('is_active', true)
        .order('sort_order', { ascending: true })

      if (error) {
        console.warn('job_types table not available, using fallback labels')
        return
      }

      if (requestId === jobTypesRequestId.current && activeBusinessRef.current === targetBusinessId) setJobTypes(data ?? [])
    } catch (err) {
      console.warn('Failed to load job types:', err)
    }
  }, [businessId])

  // Helper function to get job type label
  const getJobTypeLabel = (typeId: string): string => {
    const found = jobTypes.find(jt => jt.id === typeId)
    if (found) return found.label
    // Fallback to old hardcoded values
    return JOB_TYPE_FALLBACK[typeId] || typeId
  }

  // Helper function to get job type color
  const getJobTypeColor = (typeId: string): string => {
    const found = jobTypes.find(jt => jt.id === typeId)
    if (found) return found.color
    return '#111111' // Default neutral
  }

  // Helper function to get job type color classes for badges
  const getJobTypeColorClass = (typeId: string): string => {
    const color = getJobTypeColor(typeId)
    // Map persisted job-type colors onto the canonical semantic tokens. Colors
    // outside this set (including legacy indigo/violet values) resolve to the
    // primary treatment rather than reintroducing retired identity tokens.
    const colorMap: Record<string, string> = {
      '#10B981': 'bg-[var(--av-success-soft)] text-[var(--av-success)]',   // green
      '#F59E0B': 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',  // amber
      '#EF4444': 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',       // red
    }
    return colorMap[color] || 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'
  }

  const loadJobs = useCallback(async () => {
    const targetBusinessId = businessId
    const requestId = ++loadRequestId.current
    if (!targetBusinessId) { setJobs([]); setLoading(false); return }
    setLoading(true)
    setError(null)
    try {
      const { data, error } = await supabase
        .from('jobs')
        .select('*')
        .eq('business_id', targetBusinessId)
        .order('created_at', { ascending: false })
      
      if (error) throw error
      if (requestId !== loadRequestId.current || activeBusinessRef.current !== targetBusinessId) return
      setJobs((data as Job[]) ?? [])
    } catch (err) {
      if (requestId !== loadRequestId.current || activeBusinessRef.current !== targetBusinessId) return
      console.error('Failed to load jobs:', err)
      setError('Projects could not be loaded. Your existing project data has not been changed.')
      showToast('Failed to load jobs', 'error')
    } finally {
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) setLoading(false)
    }
  }, [businessId, showToast])

  useEffect(() => {
    setJobs([])
    setJobTypes([])
    setSelectedJob(null)
    setShowNewJob(false)
    setSearchQuery('')
    setTypeFilter('all')
    setStageFilter('all')
    setNewJob({ title: '', client_name: '', client_phone: '', client_email: '', type: 'general', location: '', estimated_value: 0, start_date: '', end_date: '' })
    void loadJobTypes()
    void loadJobs()
  }, [businessId, loadJobTypes, loadJobs])

  const createJob = async () => {
    if (!businessId) return
    if (staffContextLoading) return
    if (!activeStaffId) { showToast('Your account needs an employee profile in this workspace before it can create a job.', 'error'); return }
    const targetBusinessId = businessId
    const targetStaffId = activeStaffId
    if (!newJob.title || !newJob.client_name) {
      showToast('Please fill required fields', 'error')
      return
    }

    try {
      const jobNumber = `JOB-${Date.now().toString().slice(-6)}`
      
      const { data, error } = await supabase
        .from('jobs')
        .insert({
          job_number: jobNumber,
          title: newJob.title,
          client_name: newJob.client_name,
          client_phone: newJob.client_phone,
          client_email: newJob.client_email,
          type: newJob.type,
          location: newJob.location,
          value: newJob.estimated_value,
          stage: 'enquiry',
          start_date: newJob.start_date,
          end_date: newJob.end_date,
          staff_id: targetStaffId,
          business_id: targetBusinessId,
        })
        .select()
        .single()

      if (error) throw error
      if (activeBusinessRef.current !== targetBusinessId) {
        showToast('The job was created in your previous workspace. Switch back to review it.', 'success')
        return
      }

      setJobs(prev => [data as Job, ...prev])
      setShowNewJob(false)
      setNewJob({
        title: '', client_name: '', client_phone: '', client_email: '',
        type: 'general', location: '', estimated_value: 0, start_date: '', end_date: '',
      })
      showToast('Job created!', 'success')
    } catch (err) {
      console.error('Failed to create job:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to create job', 'error')
    }
  }

  const updateJobStage = async (job: Job, newStage: PipelineStage) => {
    if (!businessId || job.business_id !== businessId) return
    const targetBusinessId = businessId
    try {
      const { error } = await supabase
        .from('jobs')
        .update({ stage: newStage })
        .eq('id', job.id)
        .eq('business_id', targetBusinessId)

      if (error) throw error
      if (activeBusinessRef.current !== targetBusinessId) {
        showToast('The project stage was updated in your previous workspace.', 'success')
        return
      }

      setJobs(prev => prev.map(j => j.id === job.id ? { ...j, stage: newStage } : j))
      if (selectedJob?.id === job.id) {
        setSelectedJob(prev => prev ? { ...prev, stage: newStage } : null)
      }
      showToast(`Job moved to ${PIPELINE_STAGES.find(s => s.key === newStage)?.label}`, 'success')
    } catch (err) {
      console.error('Failed to update job:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to update job', 'error')
    }
  }

  const deleteJob = async (id: string) => {
    if (!businessId || !jobs.some(job => job.id === id && job.business_id === businessId)) return
    const targetBusinessId = businessId
    if (!confirm('Delete this job?')) return
    
    try {
      const { error } = await supabase.from('jobs').delete().eq('id', id).eq('business_id', targetBusinessId)
      if (error) throw error
      if (activeBusinessRef.current !== targetBusinessId) {
        showToast('The project was deleted in your previous workspace.', 'success')
        return
      }

      setJobs(prev => prev.filter(j => j.id !== id))
      if (selectedJob?.id === id) setSelectedJob(null)
      showToast('Job deleted', 'success')
    } catch (err) {
      console.error('Failed to delete job:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to delete job', 'error')
    }
  }

  const filteredJobs = jobs.filter(job => {
    if (typeFilter !== 'all' && job.type !== typeFilter) return false
    if (stageFilter !== 'all' && job.stage !== stageFilter) return false
    if (searchQuery) {
      const query = searchQuery.toLowerCase()
      return (
        job.title.toLowerCase().includes(query) ||
        job.client_name.toLowerCase().includes(query) ||
        job.job_number.toLowerCase().includes(query) ||
        job.location?.toLowerCase().includes(query)
      )
    }
    return true
  })

  // Stats
  const stats = {
    total: jobs.length,
    active: jobs.filter(j => ['in_progress', 'materials_allocated', 'inspection'].includes(j.stage)).length,
    value: jobs.reduce((sum, j) => sum + j.value, 0),
    overdue: jobs.filter(j => {
      if (!j.end_date) return false
      return new Date(j.end_date) < new Date() && j.stage !== 'paid'
    }).length,
  }

  if (!businessId) return <AvenizeState kind="empty" title="Choose a business workspace" description="Select a subsidiary to view its jobs and project pipeline." />

  return (
    <div className="pb-20">
      <AvenizePageHeader title="Jobs & Projects" description="Track projects, restoration, real estate, and paint production">
        <Link
          to="/app/projects/templates"
          className="flex items-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm font-medium hover:bg-[var(--av-surface-2)]"
        >
          Templates
        </Link>
        <Link
          to="/app/settings/projects"
          className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg text-[var(--av-text)]"
          title="Project Settings"
          aria-label="Project Settings"
        >
          <Settings size={18} />
        </Link>
        <button
          onClick={() => setShowNewJob(true)}
          disabled={staffContextLoading || !activeStaffId}
          title={staffContextError ?? (!activeStaffId ? 'An employee profile in this workspace is required to create a job.' : undefined)}
          className="flex items-center gap-2 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium disabled:opacity-50 disabled:cursor-not-allowed"
        >
          <Plus size={16} />
          New Job
        </button>
      </AvenizePageHeader>
      {staffContextError && <p role="status" className="mb-4 rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning)]/5 px-4 py-3 text-sm text-[var(--av-text-secondary)]">{staffContextError}</p>}
      {!staffContextLoading && !staffContextError && !activeStaffId && <p role="status" className="mb-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">Your employee profile is not linked to this workspace. You can view projects, but a workspace admin must add your profile before you can create a job.</p>}

      {/* Stats Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-6">
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <p className="text-xs text-[var(--av-text)] mb-1">Total Jobs</p>
          <p className="text-2xl font-bold">{stats.total}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <p className="text-xs text-[var(--av-text)] mb-1">Active</p>
          <p className="text-2xl font-bold text-[var(--av-text)]">{stats.active}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <p className="text-xs text-[var(--av-text)] mb-1">Total Value</p>
          <p className="text-lg font-bold text-[var(--av-primary, #111111)]">{formatCurrency(stats.value)}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <p className="text-xs text-[var(--av-text)] mb-1">Overdue</p>
          <p className="text-2xl font-bold text-[var(--av-danger)]">{stats.overdue}</p>
        </div>
      </div>

      {/* Pipeline Kanban */}
      <div className="mb-6 overflow-x-auto">
        <h2 className="font-medium mb-3">Pipeline</h2>
        <div className="flex gap-2 min-w-max pb-2">
          {PIPELINE_STAGES.map((stage) => {
            const count = jobs.filter(j => j.stage === stage.key).length
            return (
              <button
                key={stage.key}
                onClick={() => setStageFilter(stageFilter === stage.key ? 'all' : stage.key)}
                className={`px-3 py-2 rounded-lg text-xs font-medium whitespace-nowrap transition-colors ${
                  stageFilter === stage.key
                    ? 'avenize-gradient text-white'
                    : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)] hover:bg-[var(--av-surface-elevated)]'
                }`}
              >
                {stage.label} ({count})
              </button>
            )
          })}
        </div>
      </div>

      {/* Filters */}
      <div className="flex flex-wrap gap-3 mb-6">
        <div className="flex-1 min-w-[200px] relative">
          <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search jobs, clients..."
            className="w-full pl-9 pr-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm bg-[var(--av-surface-elevated)]"
          />
        </div>
        <select
          value={typeFilter}
          onChange={(e) => setTypeFilter(e.target.value)}
          className="px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm bg-[var(--av-surface-elevated)]"
        >
          <option value="all">All Types</option>
          {jobTypes.length > 0 ? (
            jobTypes.map(jt => (
              <option key={jt.id} value={jt.id}>{jt.label}</option>
            ))
          ) : (
            // Fallback options
            <>
              <option value="general">General</option>
              <option value="restoration">Restoration</option>
              <option value="real_estate">Real Estate</option>
              <option value="paint_production">Paint Production</option>
            </>
          )}
        </select>
      </div>

      {/* Jobs List */}
      {error ? (
        <AvenizeState kind="error" title="Projects are unavailable" description={error}>
          <button type="button" onClick={() => void loadJobs()} className="avenize-state__action">Try again</button>
        </AvenizeState>
      ) : loading ? (
        <AvenizeState kind="loading" title="Preparing your projects" description="Loading your project pipeline." />
      ) : filteredJobs.length === 0 ? (
        <AvenizeState
          kind={searchQuery || typeFilter !== 'all' || stageFilter !== 'all' ? 'no-results' : 'first-use'}
          title={searchQuery || typeFilter !== 'all' || stageFilter !== 'all' ? 'No matching projects' : 'No projects yet'}
          description={searchQuery || typeFilter !== 'all' || stageFilter !== 'all' ? 'Try adjusting your search or filters.' : 'Create your first project to start tracking delivery, value and deadlines.'}
        >
          {!searchQuery && typeFilter === 'all' && stageFilter === 'all' && (
            <button type="button" onClick={() => setShowNewJob(true)} className="avenize-state__action">Create project</button>
          )}
        </AvenizeState>
      ) : (
        <div className="space-y-3">
          {filteredJobs.map((job) => (
            <div
              key={job.id}
              className="av-visual-card av-visual-card--workspace bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4 hover:border-[var(--av-primary, #111111)]/20 transition-colors cursor-pointer"
              onClick={() => setSelectedJob(job)}
            >
              <div className="flex items-start justify-between mb-2">
                <div>
                  <div className="flex items-center gap-2 mb-1">
                    <span className="text-xs font-mono text-[var(--av-text)]">{job.job_number}</span>
                    <span className={`px-2 py-0.5 rounded text-xs font-medium ${getJobTypeColorClass(job.type)}`}>
                      {getJobTypeLabel(job.type)}
                    </span>
                  </div>
                  <h3 className="font-medium">{job.title}</h3>
                  <p className="text-sm text-[var(--av-text)]">{job.client_name}</p>
                </div>
                <div className="text-right">
                  <p className="font-semibold text-[var(--av-primary, #111111)]">{formatCurrency(job.value)}</p>
                  <span className={`inline-block px-2 py-0.5 rounded text-xs font-medium mt-1 ${
                    PIPELINE_STAGES.find(s => s.key === job.stage)?.color === 'green' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' :
                    PIPELINE_STAGES.find(s => s.key === job.stage)?.color === 'red' ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' :
                    PIPELINE_STAGES.find(s => s.key === job.stage)?.color === 'yellow' ? 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' :
                    'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'
                  }`}>
                    {PIPELINE_STAGES.find(s => s.key === job.stage)?.label}
                  </span>
                </div>
              </div>
              
              <div className="flex items-center gap-4 text-xs text-[var(--av-text)] mt-3 pt-3 border-t border-[var(--av-border)]">
                {job.location && (
                  <span className="flex items-center gap-1">
                    <MapPin size={12} />
                    {job.location}
                  </span>
                )}
                {job.end_date && (
                  <span className={`flex items-center gap-1 ${
                    new Date(job.end_date) < new Date() && job.stage !== 'paid' ? 'text-[var(--av-danger)]' : ''
                  }`}>
                    <Clock size={12} />
                    Due: {formatDate(new Date(job.end_date))}
                  </span>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {/* New Job Modal */}
      {showNewJob && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setShowNewJob(false) }} kind="modal" side="center" ariaLabel="New Job">
          <div className="av-modal-panel flex w-full flex-col">
            <div className="flex items-center justify-between gap-4 border-b border-[var(--av-border)] px-4 py-4">
              <h2 className="text-lg font-semibold text-[var(--av-text)]">New Job</h2>
              <button type="button" onClick={() => setShowNewJob(false)} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X size={18} /></button>
            </div>
            <div className="min-h-0 flex-1 overflow-y-auto">
            <div className="p-4 space-y-4">
              <div>
                <label className="block text-sm font-medium mb-1">Job Type</label>
                <select
                  value={newJob.type}
                  onChange={(e) => setNewJob(prev => ({ ...prev, type: e.target.value }))}
                  className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                >
                  {jobTypes.length > 0 ? (
                    jobTypes.map(jt => (
                      <option key={jt.id} value={jt.id}>{jt.label}</option>
                    ))
                  ) : (
                    // Fallback options
                    <>
                      <option value="general">General</option>
                      <option value="restoration">Restoration</option>
                      <option value="real_estate">Real Estate</option>
                      <option value="paint_production">Paint Production</option>
                    </>
                  )}
                </select>
              </div>
              
              <div>
                <label className="block text-sm font-medium mb-1">Job Title *</label>
                <input
                  type="text"
                  value={newJob.title}
                  onChange={(e) => setNewJob(prev => ({ ...prev, title: e.target.value }))}
                  placeholder="e.g., Roof replacement at 15 Admiralty Way"
                  className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                />
              </div>
              
              <div>
                <label className="block text-sm font-medium mb-1">Client Name *</label>
                <input
                  type="text"
                  value={newJob.client_name}
                  onChange={(e) => setNewJob(prev => ({ ...prev, client_name: e.target.value }))}
                  placeholder="Client or company name"
                  className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                />
              </div>
              
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-sm font-medium mb-1">Phone</label>
                  <input
                    type="tel"
                    value={newJob.client_phone}
                    onChange={(e) => setNewJob(prev => ({ ...prev, client_phone: e.target.value }))}
                    placeholder="080XXXXXXXX"
                    className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Email</label>
                  <input
                    type="email"
                    value={newJob.client_email}
                    onChange={(e) => setNewJob(prev => ({ ...prev, client_email: e.target.value }))}
                    placeholder="client@email.com"
                    className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                  />
                </div>
              </div>
              
              <div>
                <label className="block text-sm font-medium mb-1">Location</label>
                <input
                  type="text"
                  value={newJob.location}
                  onChange={(e) => setNewJob(prev => ({ ...prev, location: e.target.value }))}
                  placeholder="Site address"
                  className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                />
              </div>
              
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-sm font-medium mb-1">Estimated Value (₦)</label>
                  <input
                    type="number"
                    value={newJob.estimated_value || ''}
                    onChange={(e) => setNewJob(prev => ({ ...prev, estimated_value: Number(e.target.value) }))}
                    placeholder="0"
                    className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">End Date</label>
                  <input
                    type="date"
                    value={newJob.end_date}
                    onChange={(e) => setNewJob(prev => ({ ...prev, end_date: e.target.value }))}
                    className="w-full px-4 py-2.5 rounded-xl border border-[var(--av-border)] text-sm"
                  />
                </div>
              </div>
              
              </div>
            </div>
            <div className="px-4 pb-4">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setShowNewJob(false) }}
                primary={{ label: 'Create Job', onClick: createJob }}
              />
            </div>
          </div>
        </AvenizeOverlay>
      )}

      {/* Job Detail Modal */}
      {selectedJob && (
        <div className="fixed inset-0 bg-black/50 flex items-start justify-center z-50 p-4 pt-12 overflow-y-auto">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-2xl mb-8">
            <div className="flex items-center justify-between p-4 border-b border-[var(--av-border)]">
              <div>
                <span className="text-xs font-mono text-[var(--av-text)]">{selectedJob.job_number}</span>
                <h2 className="font-semibold text-lg">{selectedJob.title}</h2>
              </div>
              <div className="flex items-center gap-2">
                <button
                  onClick={() => deleteJob(selectedJob.id)}
                  className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg text-[var(--av-danger)]"
                >
                  <Trash2 size={18} />
                </button>
                <button aria-label="Close"
                  onClick={() => setSelectedJob(null)}
                  className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"
                >
                  ×
                </button>
              </div>
            </div>

            <div className="p-4">
              {/* Client Info */}
              <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 mb-4">
                <h3 className="font-medium mb-2">Client</h3>
                <p className="font-medium">{selectedJob.client_name}</p>
                {selectedJob.client_phone && (
                  <p className="text-sm text-[var(--av-text-muted)] flex items-center gap-1">
                    <Phone size={14} />
                    {selectedJob.client_phone}
                  </p>
                )}
              </div>

              {/* Stage Pipeline */}
              <div className="mb-4">
                <h3 className="font-medium mb-2">Pipeline</h3>
                <div className="flex flex-wrap gap-2">
                  {PIPELINE_STAGES.map((stage, index) => {
                    const currentIndex = PIPELINE_STAGES.findIndex(s => s.key === selectedJob.stage)
                    const thisIndex = index
                    const isComplete = thisIndex <= currentIndex
                    const isCurrent = stage.key === selectedJob.stage
                    
                    return (
                      <button
                        key={stage.key}
                        onClick={() => updateJobStage(selectedJob, stage.key)}
                        className={`px-3 py-1.5 rounded-lg text-xs font-medium transition-colors ${
                          isCurrent
                            ? 'avenize-gradient text-white'
                            : isComplete
                            ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]'
                            : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'
                        }`}
                      >
                        {stage.label}
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Job Details */}
              <div className="grid grid-cols-2 gap-3 mb-4">
                <div className="av-visual-card av-visual-card--relationship bg-[var(--av-surface-elevated)] rounded-xl p-3">
                  <p className="text-xs text-[var(--av-text)]">Value</p>
                  <p className="font-semibold text-[var(--av-primary, #111111)]">{formatCurrency(selectedJob.value)}</p>
                </div>
                <div className="bg-[var(--av-surface-elevated)] rounded-xl p-3">
                  <p className="text-xs text-[var(--av-text)]">Type</p>
                  <p className="font-medium">{getJobTypeLabel(selectedJob.type)}</p>
                </div>
                {selectedJob.location && (
                  <div className="bg-[var(--av-surface-elevated)] rounded-xl p-3 col-span-2">
                    <p className="text-xs text-[var(--av-text)]">Location</p>
                    <p className="font-medium flex items-center gap-1">
                      <MapPin size={14} />
                      {selectedJob.location}
                    </p>
                  </div>
                )}
                {selectedJob.end_date && (
                  <div className="bg-[var(--av-surface-elevated)] rounded-xl p-3">
                    <p className="text-xs text-[var(--av-text)]">Due Date</p>
                    <p className={`font-medium ${
                      new Date(selectedJob.end_date) < new Date() && selectedJob.stage !== 'paid'
                        ? 'text-[var(--av-danger)]'
                        : ''
                    }`}>
                      {formatDate(new Date(selectedJob.end_date))}
                    </p>
                  </div>
                )}
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
