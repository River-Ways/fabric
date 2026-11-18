// Recruitment Page
// Manage job postings and applications pipeline

import { formatDate } from '../lib/format'
import { useState, useEffect, useMemo } from 'react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { AvenizeState } from '../components/AvenizeState'
import {
  Briefcase, Users, Plus, Search, ChevronDown, ChevronUp,
  Mail, Phone, MapPin, FileText, ExternalLink, CheckCircle2, XCircle,
  Edit2, Trash2
} from 'lucide-react'

interface JobPosting {
  id: string
  title: string
  department?: string
  location?: string
  employment_type: 'full_time' | 'part_time' | 'contract' | 'internship'
  description?: string
  requirements?: string
  salary_range?: string
  status: 'draft' | 'open' | 'closed' | 'filled'
  created_by?: string
  created_at: string
  applications_count?: number
}

interface JobApplication {
  id: string
  job_id: string
  stage_id?: string
  full_name: string
  email: string
  phone?: string
  cv_url?: string
  cover_letter?: string
  linkedin_url?: string
  status: 'new' | 'screening' | 'interview' | 'offer' | 'hired' | 'rejected'
  notes?: string
  created_at: string
  job_title?: string
  stage_name?: string
}

interface RecruitmentStage {
  id: string
  name: string
  stage_order: number
}

const EMPLOYMENT_TYPES = {
  full_time: 'Full-time',
  part_time: 'Part-time',
  contract: 'Contract',
  internship: 'Internship',
}

const STATUS_COLORS = {
  draft: 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)]',
  open: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  closed: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  filled: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
}

const APPLICATION_TRANSITIONS: Record<JobApplication['status'], JobApplication['status'][]> = {
  new: ['screening', 'rejected'],
  screening: ['interview', 'rejected'],
  interview: ['offer', 'rejected'],
  offer: ['hired', 'rejected'],
  hired: [],
  rejected: [],
}

const APPLICATION_STATUS_COLORS = {
  new: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  screening: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  interview: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  offer: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  hired: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  rejected: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
}

export default function RecruitmentPage() {
  const { staff } = useAuth()
  const { showToast } = useToast()

  const [activeTab, setActiveTab] = useState<'postings' | 'applications'>('postings')
  const [postings, setPostings] = useState<JobPosting[]>([])
  const [applications, setApplications] = useState<JobApplication[]>([])
  const [,setStages] = useState<RecruitmentStage[]>([])
  const [loading, setLoading] = useState(true)
  const [applicationsLoading, setApplicationsLoading] = useState(true)
  const [postingsError, setPostingsError] = useState<string | null>(null)
  const [applicationsError, setApplicationsError] = useState<string | null>(null)
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState<string>('all')
  const [showModal, setShowModal] = useState(false)
  const [editingPosting, setEditingPosting] = useState<JobPosting | null>(null)
  const [expandedPosting, setExpandedPosting] = useState<string | null>(null)
  const [expandedApplication, setExpandedApplication] = useState<string | null>(null)
  const [postingToDelete, setPostingToDelete] = useState<string | null>(null)
  const [deletingPosting, setDeletingPosting] = useState(false)

  // Form state
  const [formData, setFormData] = useState({
    title: '',
    department: '',
    location: '',
    employment_type: 'full_time' as JobPosting['employment_type'],
    description: '',
    requirements: '',
    salary_range: '',
    status: 'draft' as JobPosting['status'],
  })

  const canManage = Boolean(staff?.business_id && ['owner', 'admin', 'manager'].includes(staff.role || ''))
  const canDelete = Boolean(staff?.business_id && ['owner', 'admin'].includes(staff.role || ''))

  useEffect(() => {
    if (staff?.business_id) {
      fetchPostings()
      fetchApplications()
      fetchStages()
    }
  }, [staff?.business_id, canManage])

  async function fetchPostings() {
    if (!staff?.business_id) {
      setPostingsError('Choose a business workspace to view recruitment records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setPostingsError(null)
    try {
      const { data, error } = await supabase
        .from('job_postings')
        .select(`
          *,
          job_applications(count)
        `)
        .eq('business_id', staff.business_id)
        .order('created_at', { ascending: false })

      if (error) throw error

      const postingsWithCount = (data || []).map(posting => ({
        ...posting,
        applications_count: posting.job_applications?.[0]?.count || 0,
      }))

      setPostings(postingsWithCount)
    } catch (error) {
      console.error('Error fetching postings:', error)
      setPostingsError('Job postings could not be loaded. The page will not treat this as an empty recruitment pipeline.')
      showToast('Failed to load job postings', 'error')
    } finally {
      setLoading(false)
    }
  }

  async function fetchApplications() {
    if (!staff?.business_id) {
      setApplicationsError('Choose a business workspace to view applications.')
      setApplicationsLoading(false)
      return
    }
    if (!canManage) {
      setApplications([])
      setApplicationsError('Candidate contact details and CVs are restricted to owners, admins and recruitment managers.')
      setApplicationsLoading(false)
      return
    }
    setApplicationsLoading(true)
    setApplicationsError(null)
    try {
      const { data, error } = await supabase
        .from('job_applications')
        .select(`
          *,
          job_postings(title)
        `)
        .eq('job_postings.business_id', staff.business_id)
        .order('created_at', { ascending: false })
      if (error) throw error
      const appsWithJobTitle = (data || []).map(app => ({
        ...app,
        job_title: app.job_postings?.title,
      }))
      setApplications(appsWithJobTitle)
    } catch (error) {
      console.error('Error fetching applications:', error)
      setApplicationsError('Applications could not be loaded. Existing application records have not been changed.')
    } finally {
      setApplicationsLoading(false)
    }
  }

  async function fetchStages() {
    if (!staff?.business_id) return

    try {
      const { data } = await supabase
        .from('recruitment_stages')
        .select('*')
        .eq('business_id', staff.business_id)
        .order('stage_order')

      if (data) setStages(data)
    } catch (error) {
      console.error('Error fetching stages:', error)
    }
  }

  // Filter postings
  const filteredPostings = useMemo(() => {
    return postings.filter(posting => {
      if (searchQuery) {
        const query = searchQuery.toLowerCase()
        if (!posting.title.toLowerCase().includes(query) &&
            !posting.department?.toLowerCase().includes(query)) {
          return false
        }
      }
      if (statusFilter !== 'all' && posting.status !== statusFilter) return false
      return true
    })
  }, [postings, searchQuery, statusFilter])

  // Filter applications
  const filteredApplications = useMemo(() => {
    return applications.filter(app => {
      if (searchQuery) {
        const query = searchQuery.toLowerCase()
        if (!app.full_name.toLowerCase().includes(query) &&
            !app.email.toLowerCase().includes(query) &&
            !app.job_title?.toLowerCase().includes(query)) {
          return false
        }
      }
      if (statusFilter !== 'all' && app.status !== statusFilter) return false
      return true
    })
  }, [applications, searchQuery, statusFilter])

  // Stats
  const stats = useMemo(() => ({
    totalPostings: postings.length,
    openPostings: postings.filter(p => p.status === 'open').length,
    totalApplications: applications.length,
    newApplications: applications.filter(a => a.status === 'new').length,
    interviews: applications.filter(a => a.status === 'interview').length,
    hired: applications.filter(a => a.status === 'hired').length,
  }), [postings, applications])

  function openModal(posting?: JobPosting) {
    if (posting) {
      setEditingPosting(posting)
      setFormData({
        title: posting.title,
        department: posting.department || '',
        location: posting.location || '',
        employment_type: posting.employment_type as JobPosting['employment_type'],
        description: posting.description || '',
        requirements: posting.requirements || '',
        salary_range: posting.salary_range || '',
        status: posting.status,
      })
    } else {
      setEditingPosting(null)
      setFormData({
        title: '',
        department: '',
        location: '',
        employment_type: 'full_time',
        description: '',
        requirements: '',
        salary_range: '',
        status: 'draft',
      })
    }
    setShowModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.business_id || !canManage) {
      showToast('Only an owner, admin or manager can manage job postings', 'error')
      return
    }
    try {
      const { error } = await supabase.rpc('save_job_posting', {
        p_business_id: staff.business_id,
        p_posting_id: editingPosting?.id || null,
        p_title: formData.title,
        p_department: formData.department,
        p_location: formData.location,
        p_employment_type: formData.employment_type,
        p_description: formData.description,
        p_requirements: formData.requirements,
        p_salary_range: formData.salary_range,
      })
      if (error) throw error
      showToast(editingPosting ? 'Job posting updated' : 'Draft job posting created', 'success')
      setShowModal(false)
      await fetchPostings()
    } catch (error) {
      console.error('Error saving posting:', error)
      showToast(error instanceof Error ? error.message : 'Failed to save job posting', 'error')
    }
  }

  async function deletePosting(id: string) {
    if (!canDelete || !staff?.business_id || deletingPosting) return
    setDeletingPosting(true)
    try {
      const { error } = await supabase.rpc('delete_job_posting', {
        p_business_id: staff.business_id,
        p_posting_id: id,
      })
      if (error) throw error
      showToast('Draft posting deleted; audit history retained', 'success')
      setPostingToDelete(null)
      await fetchPostings()
    } catch (error) {
      console.error('Error deleting posting:', error)
      showToast(error instanceof Error ? error.message : 'Posting could not be deleted', 'error')
    } finally {
      setDeletingPosting(false)
    }
  }

  async function transitionPosting(id: string, nextStatus: 'open' | 'closed' | 'filled') {
    if (!canManage || !staff?.business_id) return
    try {
      const { error } = await supabase.rpc('transition_job_posting', {
        p_business_id: staff.business_id,
        p_posting_id: id,
        p_next_status: nextStatus,
      })
      if (error) throw error
      showToast(nextStatus === 'open' ? 'Posting published' : nextStatus === 'closed' ? 'Posting closed' : 'Posting marked filled', 'success')
      await fetchPostings()
    } catch (error) {
      console.error('Error transitioning posting:', error)
      showToast(error instanceof Error ? error.message : 'Posting status could not be changed', 'error')
    }
  }

  async function updateApplicationStatus(id: string, status: JobApplication['status']) {
    if (!canManage || !staff?.business_id) return
    try {
      const { error } = await supabase.rpc('update_job_application_status', {
        p_business_id: staff.business_id,
        p_application_id: id,
        p_next_status: status,
      })
      if (error) throw error
      showToast('Applicant moved to ' + status, 'success')
      await fetchApplications()
    } catch (error) {
      console.error('Error updating application:', error)
      showToast(error instanceof Error ? error.message : 'Applicant status could not be changed', 'error')
    }
  }

  return (
    <div className="min-h-screen bg-[var(--av-surface-2)]">
      {/* Header */}
      <div className="bg-[var(--av-surface)] border-b border-[var(--av-border)] px-6 py-4">
        <AvenizePageHeader title="Recruitment" description="Manage job postings and track applicants">
          {canManage && (
            <button
              onClick={() => openModal()}
              className="min-h-11 px-4 py-2 bg-[var(--av-primary)] text-[var(--av-on-primary)] rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] flex items-center gap-2"
            >
              <Plus className="w-4 h-4" />
              New Job Posting
            </button>
          )}
        </AvenizePageHeader>
      </div>

      <div className="p-6">
        {/* Stats */}
        <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
          {[
            { label: 'Open Positions', value: stats.openPostings, color: 'blue' },
            { label: 'Total Applications', value: stats.totalApplications, color: 'gray' },
            { label: 'New Applications', value: stats.newApplications, color: 'amber' },
            { label: 'Hired', value: stats.hired, color: 'green' },
          ].map(({ label, value }) => (
            <div key={label} className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
              <p className="text-2xl font-bold text-[var(--av-text)]">{value}</p>
              <p className="text-sm text-[var(--av-text-muted)]">{label}</p>
            </div>
          ))}
        </div>

        {/* Tabs */}
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] mb-6">
          <div className="border-b border-[var(--av-border)]">
            <div className="flex">
              <button
                onClick={() => setActiveTab('postings')}
                className={`px-6 py-3 text-sm font-medium border-b-2 ${
                  activeTab === 'postings'
                    ? 'border-[var(--av-primary)] text-[var(--av-primary)]'
                    : 'border-transparent text-[var(--av-text-muted)] hover:text-[var(--av-text-secondary)]'
                }`}
              >
                Job Postings
              </button>
              <button
                onClick={() => setActiveTab('applications')}
                className={`px-6 py-3 text-sm font-medium border-b-2 ${
                  activeTab === 'applications'
                    ? 'border-[var(--av-primary)] text-[var(--av-primary)]'
                    : 'border-transparent text-[var(--av-text-muted)] hover:text-[var(--av-text-secondary)]'
                }`}
              >
                Applications
              </button>
            </div>
          </div>

          {/* Filters */}
          <div className="p-4 flex flex-wrap gap-4">
            <div className="flex-1 min-w-[200px]">
              <div className="relative">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--av-text-disabled)]" />
                <input
                  type="text"
                  placeholder={`Search ${activeTab}...`}
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className="w-full pl-10 pr-4 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
              </div>
            </div>

            {activeTab === 'postings' ? (
              <select
                value={statusFilter}
                onChange={(e) => setStatusFilter(e.target.value)}
                className="px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
              >
                <option value="all">All Status</option>
                <option value="draft">Draft</option>
                <option value="open">Open</option>
                <option value="closed">Closed</option>
                <option value="filled">Filled</option>
              </select>
            ) : (
              <select
                value={statusFilter}
                onChange={(e) => setStatusFilter(e.target.value)}
                className="px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
              >
                <option value="all">All Status</option>
                <option value="new">New</option>
                <option value="screening">Screening</option>
                <option value="interview">Interview</option>
                <option value="offer">Offer</option>
                <option value="hired">Hired</option>
                <option value="rejected">Rejected</option>
              </select>
            )}
          </div>
        </div>

        {/* Content */}
        {activeTab === 'postings' ? (
          <div className="space-y-4">
            {loading ? (
              <AvenizeState kind="loading" title="Loading job postings" description="Preparing your recruitment pipeline." />
            ) : postingsError ? (
              <AvenizeState kind="error" title="Job postings are unavailable" description={postingsError} action={{ label: 'Try again', onClick: () => void fetchPostings() }} />
            ) : filteredPostings.length === 0 ? (
              <AvenizeState
                kind={postings.length === 0 ? 'first-use' : 'no-results'}
                title={postings.length === 0 ? 'No job postings yet' : 'No matching job postings'}
                description={postings.length === 0 ? 'Create a posting to start receiving applications.' : 'Change the search or status filter to see more postings.'}
                action={canManage && postings.length === 0 ? { label: 'Create first posting', onClick: () => openModal() } : undefined}
              />
            ) : (
              filteredPostings.map((posting) => (
                <div key={posting.id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
                  <div
                    className="p-4 flex items-center gap-4 cursor-pointer hover:bg-[var(--av-surface-2)]"
                    onClick={() => setExpandedPosting(expandedPosting === posting.id ? null : posting.id)}
                  >
                    <div className={`p-2 rounded-lg ${
                      posting.status === 'open' ? 'bg-[var(--av-success-soft)]' : 'bg-[var(--av-surface-2)]'
                    }`}>
                      <Briefcase className={`w-5 h-5 ${
                        posting.status === 'open' ? 'text-[var(--av-success)]' : 'text-[var(--av-text-muted)]'
                      }`} />
                    </div>
                    <div className="flex-1 min-w-0">
                      <div className="flex items-center gap-2">
                        <h3 className="font-medium text-[var(--av-text)]">{posting.title}</h3>
                        <span className={`px-2 py-0.5 text-xs rounded-full ${STATUS_COLORS[posting.status]}`}>
                          {posting.status}
                        </span>
                      </div>
                      <div className="flex items-center gap-4 mt-1 text-sm text-[var(--av-text-muted)]">
                        {posting.department && <span>{posting.department}</span>}
                        {posting.location && <span className="flex items-center gap-1"><MapPin className="w-3 h-3" />{posting.location}</span>}
                        <span>{EMPLOYMENT_TYPES[posting.employment_type]}</span>
                        {posting.applications_count !== undefined && (
                          <span className="flex items-center gap-1">
                            <Users className="w-3 h-3" />{posting.applications_count} applicants
                          </span>
                        )}
                      </div>
                    </div>
                    <div className="flex items-center gap-2">
                      <span className="text-sm text-[var(--av-text-disabled)]">
                        {formatDate(new Date(posting.created_at))}
                      </span>
                      {expandedPosting === posting.id ? (
                        <ChevronUp className="w-5 h-5 text-[var(--av-text-disabled)]" />
                      ) : (
                        <ChevronDown className="w-5 h-5 text-[var(--av-text-disabled)]" />
                      )}
                    </div>
                  </div>

                  {expandedPosting === posting.id && (
                    <div className="border-t border-[var(--av-border)] p-4 bg-[var(--av-surface-2)]">
                      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                        <div>
                          {posting.description && (
                            <div className="mb-4">
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">Description</h4>
                              <p className="text-sm text-[var(--av-text-secondary)] whitespace-pre-wrap">{posting.description}</p>
                            </div>
                          )}
                          {posting.requirements && (
                            <div className="mb-4">
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">Requirements</h4>
                              <p className="text-sm text-[var(--av-text-secondary)] whitespace-pre-wrap">{posting.requirements}</p>
                            </div>
                          )}
                          {posting.salary_range && (
                            <div>
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">Salary Range</h4>
                              <p className="text-sm text-[var(--av-text-secondary)]">{posting.salary_range}</p>
                            </div>
                          )}
                        </div>
                        <div className="flex flex-col gap-2">
                          {canManage && (
                            <>
                              <button
                                onClick={(e) => { e.stopPropagation(); openModal(posting) }}
                                className="flex items-center gap-2 px-4 py-2 bg-[var(--av-surface)] border border-[var(--av-border)] rounded-lg text-sm hover:bg-[var(--av-surface-2)]"
                              >
                                <Edit2 className="w-4 h-4" /> Edit Posting
                              </button>
                              {['draft', 'closed'].includes(posting.status) && (
                                <button
                                  onClick={(e) => { e.stopPropagation(); void transitionPosting(posting.id, 'open') }}
                                  className="flex items-center gap-2 px-4 py-2 bg-[var(--av-success)] text-white rounded-lg text-sm hover:bg-[var(--av-success)]"
                                >
                                  <CheckCircle2 className="w-4 h-4" /> Publish
                                </button>
                              )}
                              {posting.status === 'open' && (
                                <button
                                  onClick={(e) => { e.stopPropagation(); void transitionPosting(posting.id, 'closed') }}
                                  className="flex items-center gap-2 px-4 py-2 bg-[var(--av-warning)] text-white rounded-lg text-sm hover:bg-amber-700"
                                >
                                  <XCircle className="w-4 h-4" /> Close
                                </button>
                              )}
                              {canDelete && ['draft', 'closed'].includes(posting.status) && (
                                <button
                                  onClick={(e) => { e.stopPropagation(); setPostingToDelete(posting.id) }}
                                  className="flex items-center gap-2 px-4 py-2 bg-[var(--av-danger-soft)] text-[var(--av-danger)] border border-[var(--av-danger-soft)] rounded-lg text-sm hover:bg-[var(--av-danger-soft)]"
                                >
                                  <Trash2 className="w-4 h-4" /> Delete draft
                                </button>
                              )}
                            </>
                          )}
                          {canManage && (
                            <button
                              type="button"
                              onClick={(e) => {
                                e.stopPropagation()
                                setActiveTab('applications')
                                setStatusFilter('all')
                                setSearchQuery(posting.title)
                              }}
                              className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary-soft)] text-[var(--av-primary)] border border-[var(--av-primary-soft)] rounded-lg text-sm hover:bg-[var(--av-primary-soft)]"
                            >
                              <Users className="w-4 h-4" /> View applications
                            </button>
                          )}
                        </div>
                      </div>
                    </div>
                  )}
                </div>
              ))
            )}
          </div>
        ) : (
          <div className="space-y-4">
            {applicationsLoading ? (
              <AvenizeState kind="loading" title="Loading applications" description="Retrieving applicant records." />
            ) : applicationsError ? (
              <AvenizeState kind="error" title="Applications are unavailable" description={applicationsError} action={{ label: 'Try again', onClick: () => void fetchApplications() }} />
            ) : filteredApplications.length === 0 ? (
              <AvenizeState
                kind={applications.length === 0 ? 'first-use' : 'no-results'}
                title={applications.length === 0 ? 'No applications yet' : 'No matching applications'}
                description={applications.length === 0 ? 'Applications will appear here when candidates apply to your open roles.' : 'Change the search or status filter to see more applications.'}
              />
            ) : (
              filteredApplications.map((app) => (
                <div key={app.id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
                  <div
                    className="p-4 flex items-center gap-4 cursor-pointer hover:bg-[var(--av-surface-2)]"
                    onClick={() => setExpandedApplication(expandedApplication === app.id ? null : app.id)}
                  >
                    <div className="w-10 h-10 rounded-full bg-[var(--av-surface-3)] flex items-center justify-center text-[var(--av-text-muted)] font-medium">
                      {app.full_name.split(' ').map(n => n[0]).join('').slice(0, 2)}
                    </div>
                    <div className="flex-1 min-w-0">
                      <div className="flex items-center gap-2">
                        <h3 className="font-medium text-[var(--av-text)]">{app.full_name}</h3>
                        <span className={`px-2 py-0.5 text-xs rounded-full ${APPLICATION_STATUS_COLORS[app.status]}`}>
                          {app.status}
                        </span>
                      </div>
                      <div className="flex items-center gap-4 mt-1 text-sm text-[var(--av-text-muted)]">
                        {app.job_title && <span className="flex items-center gap-1"><Briefcase className="w-3 h-3" />{app.job_title}</span>}
                        <span className="flex items-center gap-1"><Mail className="w-3 h-3" />{app.email}</span>
                        {app.phone && <span className="flex items-center gap-1"><Phone className="w-3 h-3" />{app.phone}</span>}
                      </div>
                    </div>
                    <span className="text-sm text-[var(--av-text-disabled)]">
                      {formatDate(new Date(app.created_at))}
                    </span>
                  </div>

                  {expandedApplication === app.id && (
                    <div className="border-t border-[var(--av-border)] p-4 bg-[var(--av-surface-2)]">
                      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                        <div className="space-y-4">
                          {app.cover_letter && (
                            <div>
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">Cover Letter</h4>
                              <p className="text-sm text-[var(--av-text-secondary)] whitespace-pre-wrap">{app.cover_letter}</p>
                            </div>
                          )}
                          {app.linkedin_url && (
                            <div>
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">LinkedIn</h4>
                              <a href={app.linkedin_url} target="_blank" rel="noopener noreferrer" className="text-sm text-[var(--av-primary)] hover:underline flex items-center gap-1">
                                <ExternalLink className="w-3 h-3" /> View Profile
                              </a>
                            </div>
                          )}
                          {app.cv_url && (
                            <div>
                              <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">CV/Resume</h4>
                              <a href={app.cv_url} target="_blank" rel="noopener noreferrer" className="text-sm text-[var(--av-primary)] hover:underline flex items-center gap-1">
                                <FileText className="w-3 h-3" /> View CV
                              </a>
                            </div>
                          )}
                        </div>
                        <div>
                          <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">Update Status</h4>
                          <div className="flex flex-wrap gap-2">
                            {(['new', 'screening', 'interview', 'offer', 'hired', 'rejected'] as const).map(status => (
                              <button
                                key={status}
                                onClick={() => updateApplicationStatus(app.id, status)}
                                disabled={app.status === status || !APPLICATION_TRANSITIONS[app.status].includes(status)}
                                className={`px-3 py-1.5 text-xs rounded-lg border ${
                                  app.status === status
                                    ? `${APPLICATION_STATUS_COLORS[status]} border-transparent`
                                    : 'bg-[var(--av-surface)] border-[var(--av-border)] text-[var(--av-text-muted)] hover:border-[var(--av-border-strong)]'
                                }`}
                              >
                                {status.charAt(0).toUpperCase() + status.slice(1)}
                              </button>
                            ))}
                          </div>
                        </div>
                      </div>
                    </div>
                  )}
                </div>
              ))
            )}
          </div>
        )}
      </div>

      {postingToDelete && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-[60] p-4" role="dialog" aria-modal="true" aria-labelledby="delete-posting-title">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] max-w-md w-full p-6 shadow-2xl">
            <h2 id="delete-posting-title" className="text-lg font-semibold text-[var(--av-text)]">Delete draft posting?</h2>
            <p className="text-sm text-[var(--av-text-muted)] mt-2">Only draft or closed postings with no applications can be deleted. Candidate records are never cascade-deleted.</p>
            <div className="flex justify-end gap-3 mt-6">
              <button type="button" onClick={() => setPostingToDelete(null)} disabled={deletingPosting} className="min-h-10 px-4 rounded-lg border border-[var(--av-border)] text-sm disabled:opacity-50">Cancel</button>
              <button type="button" onClick={() => void deletePosting(postingToDelete)} disabled={deletingPosting} className="min-h-10 px-4 rounded-lg bg-[var(--av-danger)] text-white text-sm disabled:opacity-50">{deletingPosting ? 'Deleting…' : 'Delete draft'}</button>
            </div>
          </div>
        </div>
      )}

      {/* Modal */}
      {showModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl max-w-2xl w-full max-h-[90vh] overflow-y-auto">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="text-lg font-semibold">
                {editingPosting ? 'Edit Job Posting' : 'Create Job Posting'}
              </h2>
            </div>
            <form onSubmit={handleSubmit} className="p-6 space-y-4">
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Job Title *</label>
                <input
                  type="text"
                  required
                  value={formData.title}
                  onChange={(e) => setFormData({ ...formData, title: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="e.g., Senior Software Engineer"
                />
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Department</label>
                  <input
                    type="text"
                    value={formData.department}
                    onChange={(e) => setFormData({ ...formData, department: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="e.g., Engineering"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Location</label>
                  <input
                    type="text"
                    value={formData.location}
                    onChange={(e) => setFormData({ ...formData, location: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="e.g., Lagos, Nigeria"
                  />
                </div>
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Employment Type</label>
                  <select
                    value={formData.employment_type}
                    onChange={(e) => setFormData({ ...formData, employment_type: e.target.value as JobPosting['employment_type'] })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="full_time">Full-time</option>
                    <option value="part_time">Part-time</option>
                    <option value="contract">Contract</option>
                    <option value="internship">Internship</option>
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Salary Range</label>
                  <input
                    type="text"
                    value={formData.salary_range}
                    onChange={(e) => setFormData({ ...formData, salary_range: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="e.g., ₦500,000 - ₦800,000"
                  />
                </div>
              </div>
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Description</label>
                <textarea
                  rows={4}
                  value={formData.description}
                  onChange={(e) => setFormData({ ...formData, description: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="Describe the role, responsibilities, and what you're looking for..."
                />
              </div>
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Requirements</label>
                <textarea
                  rows={4}
                  value={formData.requirements}
                  onChange={(e) => setFormData({ ...formData, requirements: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  placeholder="List the qualifications, skills, and experience needed..."
                />
              </div>
              {editingPosting && (
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Status</label>
                  <select
                    value={formData.status}
                    onChange={(e) => setFormData({ ...formData, status: e.target.value as JobPosting['status'] })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="draft">Draft</option>
                    <option value="open">Open</option>
                    <option value="closed">Closed</option>
                    <option value="filled">Filled</option>
                  </select>
                </div>
              )}
              <div className="flex justify-end gap-3 pt-4">
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  className="px-4 py-2 border border-[var(--av-border)] rounded-lg text-sm hover:bg-[var(--av-surface-2)]"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm hover:bg-[var(--av-primary-hover)]"
                >
                  {editingPosting ? 'Save Changes' : 'Create Posting'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  )
}
