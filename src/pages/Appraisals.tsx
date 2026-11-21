// Appraisals Page
// Employee performance reviews and evaluations

import { formatDate } from '../lib/format'
import { useState, useEffect, useMemo } from 'react'
import { useActiveBusinessStaff } from '../lib/useActiveBusinessStaff'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { hasPermission } from '../lib/permissions'
import {
  Award, Plus, Search, Star, TrendingUp, Calendar, FileText, Edit2,
  ChevronRight
} from 'lucide-react'

interface PerformanceReview {
  id: string
  staff_id: string
  reviewer_id?: string
  review_period?: string
  rating_overall?: number
  rating_quality?: number
  rating_productivity?: number
  rating_communication?: number
  rating_teamwork?: number
  goals_achieved?: string
  goals_next_period?: string
  strengths?: string
  improvements?: string
  created_at: string
  staff_name?: string
  reviewer_name?: string
  status?: 'pending' | 'manager_review' | 'completed' | 'cancelled'
  reviewee_acknowledged?: boolean
  reviewee_comments?: string | null
  reviewer_signed_at?: string | null
  reviewee_signed_at?: string | null
}

interface Staff {
  id: string
  full_name: string
  email: string
}

export default function AppraisalsPage() {
  const { businessId, activeStaff, loading: membershipLoading } = useActiveBusinessStaff()
  const { showToast } = useToast()

  const [reviews, setReviews] = useState<PerformanceReview[]>([])
  const [allStaff, setAllStaff] = useState<Staff[]>([])
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [periodFilter, setPeriodFilter] = useState<string>('all')
  const [showModal, setShowModal] = useState(false)
  const [editingReview, setEditingReview] = useState<PerformanceReview | null>(null)
  const [expandedReview, setExpandedReview] = useState<string | null>(null)

  const canManage = activeStaff ? hasPermission(activeStaff.role || 'staff', 'staff', 'manage') : false

  // Form state
  const [formData, setFormData] = useState({
    staff_id: '',
    reviewer_id: '',
    review_period: '',
    rating_overall: 3,
    rating_quality: 3,
    rating_productivity: 3,
    rating_communication: 3,
    rating_teamwork: 3,
    goals_achieved: '',
    goals_next_period: '',
    strengths: '',
    improvements: '',
  })

  useEffect(() => {
    if (membershipLoading) return
    if (businessId && activeStaff) {
      void fetchReviews()
      if (canManage) void fetchStaff()
    } else {
      setLoading(false)
      setReviews([])
      setAllStaff([])
    }
  }, [businessId, activeStaff?.id, canManage, membershipLoading])

  async function fetchReviews() {
    if (!businessId) return

    try {
      setLoading(true)
      const { data, error } = await supabase
        .from('performance_reviews')
        .select(`
          *,
          staff:staff_id(full_name),
          reviewer:reviewer_id(full_name)
        `)
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })

      if (error) throw error

      const reviewsWithNames = (data || []).map(review => ({
        ...review,
        staff_name: review.staff?.full_name,
        reviewer_name: review.reviewer?.full_name,
      }))

      setReviews(reviewsWithNames)
    } catch (error) {
      console.error('Error fetching reviews:', error)
      showToast('Failed to load performance reviews', 'error')
    } finally {
      setLoading(false)
    }
  }


  async function fetchStaff() {
    if (!businessId) return

    try {
      const { data } = await supabase
        .from('staff')
        .select('id, full_name, email')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .order('full_name')

      if (data) setAllStaff(data)
    } catch (error) {
      console.error('Error fetching staff:', error)
    }
  }

  // Filter reviews
  const filteredReviews = useMemo(() => {
    return reviews.filter(review => {
      if (searchQuery) {
        const query = searchQuery.toLowerCase()
        if (!review.staff_name?.toLowerCase().includes(query) &&
            !review.review_period?.toLowerCase().includes(query)) {
          return false
        }
      }
      if (periodFilter !== 'all' && review.review_period !== periodFilter) return false
      return true
    })
  }, [reviews, searchQuery, periodFilter])

  // Get unique periods for filter
  const uniquePeriods = useMemo(() => {
    const periods = new Set(reviews.map(r => r.review_period).filter(Boolean))
    return Array.from(periods).sort()
  }, [reviews])

  // Stats
  const stats = useMemo(() => {
    const totalReviews = reviews.length
    const ratedReviews = reviews.filter(r => Number.isFinite(r.rating_overall))
    const avgRating = ratedReviews.length > 0
      ? (ratedReviews.reduce((sum, r) => sum + (r.rating_overall || 0), 0) / ratedReviews.length).toFixed(1)
      : '0.0'
    const thisQuarter = reviews.filter(r => r.review_period?.includes(new Date().getFullYear().toString())).length
    
    return { totalReviews, avgRating, thisQuarter }
  }, [reviews])

  function openModal(review?: PerformanceReview) {
    if (review) {
      setEditingReview(review)
      setFormData({
        staff_id: review.staff_id,
        reviewer_id: review.reviewer_id || activeStaff?.id || '',
        review_period: review.review_period || '',
        rating_overall: review.rating_overall || 3,
        rating_quality: review.rating_quality || 3,
        rating_productivity: review.rating_productivity || 3,
        rating_communication: review.rating_communication || 3,
        rating_teamwork: review.rating_teamwork || 3,
        goals_achieved: review.goals_achieved || '',
        goals_next_period: review.goals_next_period || '',
        strengths: review.strengths || '',
        improvements: review.improvements || '',
      })
    } else {
      setEditingReview(null)
      setFormData({
        staff_id: '',
        reviewer_id: activeStaff?.id || '',
        review_period: '',
        rating_overall: 3,
        rating_quality: 3,
        rating_productivity: 3,
        rating_communication: 3,
        rating_teamwork: 3,
        goals_achieved: '',
        goals_next_period: '',
        strengths: '',
        improvements: '',
      })
    }
    setShowModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !activeStaff?.id || !canManage) return

    try {
      const reviewData = {
        business_id: businessId,
        staff_id: formData.staff_id,
        reviewer_id: formData.reviewer_id || null,
        review_period: formData.review_period || null,
        rating_overall: formData.rating_overall,
        rating_quality: formData.rating_quality,
        rating_productivity: formData.rating_productivity,
        rating_communication: formData.rating_communication,
        rating_teamwork: formData.rating_teamwork,
        goals_achieved: formData.goals_achieved || null,
        goals_next_period: formData.goals_next_period || null,
        strengths: formData.strengths || null,
        improvements: formData.improvements || null,
      }

      const staffIds = allStaff.map(person => person.id)
      if (!staffIds.includes(formData.staff_id) || (formData.reviewer_id && !staffIds.includes(formData.reviewer_id))) {
        showToast('Employee and reviewer must belong to this business', 'error')
        return
      }
      const ratings = [formData.rating_overall, formData.rating_quality, formData.rating_productivity, formData.rating_communication, formData.rating_teamwork]
      if (ratings.some(rating => !Number.isFinite(rating) || rating < 1 || rating > 5)) {
        showToast('Ratings must be between 1 and 5', 'error')
        return
      }

      if (editingReview) {
        const { error } = await supabase
          .from('performance_reviews')
          .update(reviewData)
          .eq('id', editingReview.id)
          .eq('staff_id', editingReview.staff_id)

        if (error) throw error
        showToast('Review updated', 'success')
      } else {
        const { error } = await supabase
          .from('performance_reviews')
          .insert(reviewData)

        if (error) throw error
        showToast('Review created', 'success')
      }

      setShowModal(false)
      fetchReviews()
    } catch (error) {
      console.error('Error saving review:', error)
      showToast('Failed to save review', 'error')
    }
  }

  async function cancelReview(id: string) {
    if (!canManage || !confirm('Cancel this review? It will remain in the audit history.')) return

    try {
      const review = reviews.find(item => item.id === id)
      if (!review || !allStaff.some(person => person.id === review.staff_id)) {
        showToast('Review not found in this business', 'error')
        return
      }
      const { data, error } = await supabase.rpc('cancel_performance_review', {
        p_review_id: id,
      })
      if (error) throw error
      if (!data?.ok) throw new Error(data?.error || 'REVIEW_CANCELLATION_FAILED')
      showToast('Review cancelled', 'success')
      await fetchReviews()
    } catch (error) {
      console.error('Error cancelling review:', error)
      showToast('Failed to cancel review', 'error')
    }
  }

  async function acknowledgeReview(id: string) {
    const comments = prompt('Optional acknowledgement comments:') || ''
    try {
      const { data, error } = await supabase.rpc('acknowledge_performance_review', {
        p_review_id: id,
        p_comments: comments.trim() || null,
      })
      if (error) throw error
      if (!data?.ok) throw new Error(data?.error || 'REVIEW_ACKNOWLEDGEMENT_FAILED')
      showToast('Your acknowledgement has been recorded', 'success')
      await fetchReviews()
    } catch (error) {
      console.error('Error acknowledging review:', error)
      showToast('Failed to acknowledge review', 'error')
    }
  }

  function renderStars(rating: number) {
    return (
      <div className="flex gap-0.5">
        {[1, 2, 3, 4, 5].map((star) => (
          <Star
            key={star}
            className={`w-4 h-4 ${star <= rating ? 'text-amber-400 fill-amber-400' : 'text-[var(--av-text-disabled)]'}`}
          />
        ))}
      </div>
    )
  }

  function RatingInput({ label, value, onChange }: { label: string; value: number; onChange: (v: number) => void }) {
    return (
      <div>
        <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">{label}</label>
        <div className="flex items-center gap-3">
          <input
            type="range"
            min={1}
            max={5}
            step={0.5}
            value={value}
            onChange={(e) => onChange(parseFloat(e.target.value))}
            className="flex-1"
          />
          <span className="w-12 text-center font-medium">{value.toFixed(1)}</span>
          <div className="flex gap-0.5">
            {[1, 2, 3, 4, 5].map((star) => (
              <button
                key={star}
                type="button"
                onClick={() => onChange(star)}
                className="focus:outline-none"
              >
                <Star className={`w-5 h-5 ${star <= value ? 'text-amber-400 fill-amber-400' : 'text-[var(--av-text-disabled)]'}`} />
              </button>
            ))}
          </div>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen bg-gray-50">
      {/* Header */}
      <div className="bg-[var(--av-surface)] border-b border-[var(--av-border)] px-6 py-4">
        <div className="flex items-center justify-between">
          <div>
            <h1 className="text-xl font-semibold text-[var(--av-text)]">Performance Appraisals</h1>
            <p className="text-sm text-[var(--av-text-muted)] mt-0.5">
              Track and manage employee performance reviews
            </p>
          </div>
          {canManage && (
            <button
              onClick={() => openModal()}
              className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] flex items-center gap-2"
            >
              <Plus className="w-4 h-4" />
              New Review
            </button>
          )}
        </div>
      </div>

      <div className="p-6">
        {/* Stats */}
        <div className="grid grid-cols-2 md:grid-cols-3 gap-4 mb-6">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-[var(--av-primary-soft)]">
                <FileText className="w-5 h-5 text-[var(--av-primary)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.totalReviews}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Total Reviews</p>
              </div>
            </div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-amber-100">
                <Star className="w-5 h-5 text-[var(--av-warning)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.avgRating}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Avg. Rating</p>
              </div>
            </div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-[var(--av-success-soft)]">
                <TrendingUp className="w-5 h-5 text-[var(--av-success)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.thisQuarter}</p>
                <p className="text-sm text-[var(--av-text-muted)]">This Year</p>
              </div>
            </div>
          </div>
        </div>

        {/* Filters */}
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] mb-6">
          <div className="p-4 flex flex-wrap gap-4">
            <div className="flex-1 min-w-[200px]">
              <div className="relative">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--av-text-disabled)]" />
                <input
                  type="text"
                  placeholder="Search reviews..."
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className="w-full pl-10 pr-4 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
              </div>
            </div>

            <select
              value={periodFilter}
              onChange={(e) => setPeriodFilter(e.target.value)}
              className="px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
            >
              <option value="all">All Periods</option>
              {uniquePeriods.map(period => (
                <option key={period} value={period}>{period}</option>
              ))}
            </select>
          </div>
        </div>

        {/* Content */}
        <div className="space-y-4">
          {loading ? (
            <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-8 text-center">
              <div className="animate-spin w-8 h-8 border-2 border-[var(--av-primary)] border-t-transparent rounded-full mx-auto"></div>
            </div>
          ) : filteredReviews.length === 0 ? (
            <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-8 text-center">
              <Award className="w-12 h-12 text-[var(--av-text-disabled)] mx-auto" />
              <p className="text-[var(--av-text-muted)] mt-2">No performance reviews found</p>
              <p className="text-sm text-[var(--av-text-disabled)] mt-1">Start tracking employee performance</p>
              {canManage && (
                <button
                  onClick={() => openModal()}
                  className="mt-4 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm hover:bg-[var(--av-primary-hover)]"
                >
                  Create First Review
                </button>
              )}
            </div>
          ) : (
            filteredReviews.map((review) => (
              <div key={review.id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
                <div
                  className="p-4 flex items-center gap-4 cursor-pointer hover:bg-gray-50"
                  onClick={() => setExpandedReview(expandedReview === review.id ? null : review.id)}
                >
                  <div className="w-10 h-10 rounded-full bg-[var(--av-primary-soft)] flex items-center justify-center text-[var(--av-primary)] font-medium">
                    {review.staff_name?.charAt(0) || '?'}
                  </div>
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center gap-2">
                      <h3 className="font-medium text-[var(--av-text)]">{review.staff_name}</h3>
                      {review.status && (
                        <span className="px-2 py-0.5 rounded-full text-xs bg-[var(--av-surface-2)] text-[var(--av-text-muted)]">
                          {review.status.replace('_', ' ')}
                        </span>
                      )}
 
                      {review.rating_overall && (
                        <span className="flex items-center gap-1 text-sm">
                          {renderStars(Math.round(review.rating_overall))}
                          <span className="text-[var(--av-text-muted)]">{review.rating_overall.toFixed(1)}</span>
                        </span>
                      )}
                    </div>
                    <div className="flex items-center gap-4 mt-1 text-sm text-[var(--av-text-muted)]">
                      {review.review_period && <span className="flex items-center gap-1"><Calendar className="w-3 h-3" />{review.review_period}</span>}
                      {review.reviewer_name && <span>Reviewed by {review.reviewer_name}</span>}
                      <span className="text-[var(--av-text-disabled)]">{formatDate(new Date(review.created_at))}</span>
                    </div>
                  </div>
                  <ChevronRight className={`w-5 h-5 text-[var(--av-text-disabled)] transition-transform ${expandedReview === review.id ? 'rotate-90' : ''}`} />
                </div>

                {expandedReview === review.id && (
                  <div className="border-t border-[var(--av-border)] p-4 bg-gray-50">
                    <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
                      {/* Ratings */}
                      <div>
                        <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-3">Ratings</h4>
                        <div className="space-y-3">
                          {[
                            { label: 'Overall', value: review.rating_overall },
                            { label: 'Quality', value: review.rating_quality },
                            { label: 'Productivity', value: review.rating_productivity },
                            { label: 'Communication', value: review.rating_communication },
                            { label: 'Teamwork', value: review.rating_teamwork },
                          ].filter(r => r.value).map(({ label, value }) => (
                            <div key={label} className="flex items-center justify-between">
                              <span className="text-sm text-[var(--av-text-muted)]">{label}</span>
                              <div className="flex items-center gap-2">
                                {renderStars(Math.round(value || 0))}
                                <span className="text-sm font-medium text-[var(--av-text-secondary)] w-8">{value?.toFixed(1)}</span>
                              </div>
                            </div>
                          ))}
                        </div>
                      </div>

                      {/* Feedback */}
                      <div className="space-y-4">
                        {review.strengths && (
                          <div>
                            <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-1">Strengths</h4>
                            <p className="text-sm text-[var(--av-text-secondary)]">{review.strengths}</p>
                          </div>
                        )}
                        {review.improvements && (
                          <div>
                            <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-1">Areas for Improvement</h4>
                            <p className="text-sm text-[var(--av-text-secondary)]">{review.improvements}</p>
                          </div>
                        )}
                        {review.goals_achieved && (
                          <div>
                            <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-1">Goals Achieved</h4>
                            <p className="text-sm text-[var(--av-text-secondary)]">{review.goals_achieved}</p>
                          </div>
                        )}
                        {review.goals_next_period && (
                          <div>
                            <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-1">Goals for Next Period</h4>
                            <p className="text-sm text-[var(--av-text-secondary)]">{review.goals_next_period}</p>
                          </div>
                        )}
                        {review.reviewee_comments && (
                          <div>
                            <h4 className="text-xs font-medium text-[var(--av-text-muted)] uppercase mb-1">Employee acknowledgement</h4>
                            <p className="text-sm text-[var(--av-text-secondary)]">{review.reviewee_comments}</p>
                          </div>
                        )}
                      </div>
                    </div>

                    <div className="flex flex-wrap gap-2 mt-4 pt-4 border-t border-[var(--av-border)]">
                      {canManage && review.status !== 'completed' && review.status !== 'cancelled' && (
                        <>
                          <button
                            onClick={() => openModal(review)}
                            className="flex items-center gap-2 px-3 py-2 bg-[var(--av-surface)] border border-[var(--av-border)] rounded-lg text-sm hover:bg-gray-50"
                          >
                            <Edit2 className="w-4 h-4" /> Edit
                          </button>
                          <button
                            onClick={() => cancelReview(review.id)}
                            className="flex items-center gap-2 px-3 py-2 bg-[var(--av-danger-soft)] text-[var(--av-danger)] border border-[var(--av-danger-soft)] rounded-lg text-sm hover:bg-[var(--av-danger-soft)]"
                          >
                            Cancel review
                          </button>
                        </>
                      )}
                      {activeStaff?.id === review.staff_id && review.status === 'manager_review' && !review.reviewee_acknowledged && (
                        <button
                          onClick={() => acknowledgeReview(review.id)}
                          className="px-3 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm"
                        >
                          Acknowledge review
                        </button>
                      )}
                      {review.reviewee_acknowledged && (
                        <span className="text-xs text-[var(--av-success)] self-center">Employee acknowledged</span>
                      )}
                    </div>
                  </div>
                )}
              </div>
            ))
          )}
        </div>
      </div>

      {/* Modal */}
      {showModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl max-w-2xl w-full max-h-[90vh] overflow-y-auto">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="text-lg font-semibold">
                {editingReview ? 'Edit Performance Review' : 'New Performance Review'}
              </h2>
            </div>
            <form onSubmit={handleSubmit} className="p-6 space-y-4">
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Employee *</label>
                  <select
                    required
                    disabled={!!editingReview}
                    value={formData.staff_id}
                    onChange={(e) => setFormData({ ...formData, staff_id: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="">Select employee</option>
                    {allStaff.map(s => (
                      <option key={s.id} value={s.id}>{s.full_name}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Review Period</label>
                  <input
                    type="text"
                    value={formData.review_period}
                    onChange={(e) => setFormData({ ...formData, review_period: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="e.g., Q1 2024"
                  />
                </div>
              </div>

              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Reviewer</label>
                <select
                  disabled={!!editingReview}
                  value={formData.reviewer_id}
                  onChange={(e) => setFormData({ ...formData, reviewer_id: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                >
                  <option value="">Select reviewer</option>
                  {allStaff.map(s => (
                    <option key={s.id} value={s.id}>{s.full_name}</option>
                  ))}
                </select>
              </div>

              <div className="border-t border-[var(--av-border)] pt-4">
                <h4 className="text-sm font-medium text-[var(--av-text)] mb-4">Performance Ratings</h4>
                <div className="space-y-4">
                  <RatingInput
                    label="Overall Performance"
                    value={formData.rating_overall}
                    onChange={(v) => setFormData({ ...formData, rating_overall: v })}
                  />
                  <RatingInput
                    label="Quality of Work"
                    value={formData.rating_quality}
                    onChange={(v) => setFormData({ ...formData, rating_quality: v })}
                  />
                  <RatingInput
                    label="Productivity"
                    value={formData.rating_productivity}
                    onChange={(v) => setFormData({ ...formData, rating_productivity: v })}
                  />
                  <RatingInput
                    label="Communication"
                    value={formData.rating_communication}
                    onChange={(v) => setFormData({ ...formData, rating_communication: v })}
                  />
                  <RatingInput
                    label="Teamwork"
                    value={formData.rating_teamwork}
                    onChange={(v) => setFormData({ ...formData, rating_teamwork: v })}
                  />
                </div>
              </div>

              <div className="border-t border-[var(--av-border)] pt-4 space-y-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Strengths</label>
                  <textarea
                    rows={2}
                    value={formData.strengths}
                    onChange={(e) => setFormData({ ...formData, strengths: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="Key strengths and accomplishments..."
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Areas for Improvement</label>
                  <textarea
                    rows={2}
                    value={formData.improvements}
                    onChange={(e) => setFormData({ ...formData, improvements: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="Areas where the employee can improve..."
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Goals Achieved</label>
                  <textarea
                    rows={2}
                    value={formData.goals_achieved}
                    onChange={(e) => setFormData({ ...formData, goals_achieved: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="Goals accomplished during this period..."
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Goals for Next Period</label>
                  <textarea
                    rows={2}
                    value={formData.goals_next_period}
                    onChange={(e) => setFormData({ ...formData, goals_next_period: e.target.value })}
                    className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                    placeholder="Goals for the upcoming period..."
                  />
                </div>
              </div>

              <div className="flex justify-end gap-3 pt-4">
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  className="px-4 py-2 border border-[var(--av-border)] rounded-lg text-sm hover:bg-gray-50"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm hover:bg-[var(--av-primary-hover)]"
                >
                  {editingReview ? 'Save Changes' : 'Create Review'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  )
}
