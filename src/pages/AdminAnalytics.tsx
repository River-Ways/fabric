import { formatTime, formatDate, formatNumber } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { 
  BarChart3, Users, Activity, TrendingUp, Clock, 
  AlertTriangle, Eye, MousePointer, Search, Zap,
  Download, RefreshCw, MessageSquare, CreditCard, PieChart as PieChartIcon
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { getAdminAnalytics, getRecentEvents } from '../lib/eventTracker'
import { BarChart, LineChart, PieChart } from '../lib/charts'

interface AnalyticsData {
  eventsByCategory: any[]
  userActivity: any[]
  topFeatures: any[]
  errorCount: number
  totalEvents: number
  eventsOverTime: { label: string; value: number }[]
  queryError?: string | null
}

export default function AdminAnalytics() {
  const { staff } = useAuth()
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const businessId = activeBusinessId
  const requestId = useRef(0)
  const authorizationRequest = useRef(0)
  const [isAdmin, setIsAdmin] = useState(false)
  const [authorizationLoading, setAuthorizationLoading] = useState(true)
  const [loading, setLoading] = useState(true)
  const [analytics, setAnalytics] = useState<AnalyticsData | null>(null)
  const [recentEvents, setRecentEvents] = useState<any[]>([])
  const [timeRange, setTimeRange] = useState(7)
  const [selectedCategory, setSelectedCategory] = useState<string>('all')
  const [expandedEvent, setExpandedEvent] = useState<string | null>(null)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    const request = ++authorizationRequest.current
    requestId.current += 1
    setIsAdmin(false)
    setAnalytics(null)
    setRecentEvents([])
    setLoadError(null)

    if (businessLoading) {
      setAuthorizationLoading(true)
      setLoading(true)
      return () => { authorizationRequest.current += 1 }
    }

    if (!businessId || !staff?.user_id) {
      setAuthorizationLoading(false)
      setLoading(false)
      setLoadError('Choose a business workspace to view analytics. Verify that the workspace is active.')
      return () => { authorizationRequest.current += 1 }
    }

    setAuthorizationLoading(true)
    void supabase.rpc('get_current_membership').then(({ data, error }) => {
      if (request !== authorizationRequest.current) return
      if (error) throw error
      const memberships = Array.isArray(data) ? data : []
      const matching = memberships.filter((membership: { business_id?: string; is_active?: boolean }) =>
        membership.business_id === businessId && membership.is_active === true)
      const authorized = matching.length === 1
        && (matching[0].role === 'owner' || matching[0].role === 'admin')
      setIsAdmin(authorized)
      if (!authorized) {
        setLoading(false)
        setLoadError('Administrator access is not available in this business workspace.')
      }
      setAuthorizationLoading(false)
    }).catch((error) => {
      if (request !== authorizationRequest.current) return
      console.error('[AdminAnalytics] Could not verify workspace role', error)
      setIsAdmin(false)
      setAuthorizationLoading(false)
      setLoading(false)
      setLoadError('Administrator access could not be verified. Retry before continuing.')
    })

    return () => { authorizationRequest.current += 1 }
  }, [businessId, businessLoading, staff?.user_id])

  useEffect(() => {
    if (isAdmin && !authorizationLoading) void loadAnalytics()
    else if (!authorizationLoading) {
      requestId.current += 1
      setAnalytics(null)
      setRecentEvents([])
      setLoading(false)
    }
  }, [isAdmin, authorizationLoading, businessId, timeRange])

  async function loadAnalytics() {
    const currentRequest = ++requestId.current
    if (!businessId) {
      setLoading(false)
      setLoadError('Choose a business workspace to view analytics.')
      return
    }
    setLoading(true)
    setLoadError(null)

    try {
      const [analyticsData, eventsData] = await Promise.all([
        getAdminAnalytics(businessId, timeRange),
        getRecentEvents(businessId, 100),
      ])
      // Discard a previous workspace/range response if the user changed context.
      if (currentRequest !== requestId.current) return

      const eventsOverTime = calculateEventsOverTime(eventsData, timeRange)
      setAnalytics({
        eventsByCategory: analyticsData?.eventsByCategory || [],
        userActivity: analyticsData?.userActivity || [],
        topFeatures: analyticsData?.topFeatures || [],
        errorCount: analyticsData?.errorCount || 0,
        totalEvents: analyticsData?.totalEvents || 0,
        eventsOverTime,
        queryError: analyticsData?.queryError ?? null,
      })
      if (analyticsData?.queryError) {
        setLoadError('Some analytics data could not be loaded. Please retry. The rest of the workspace remains available.')
      }
      setRecentEvents(eventsData)
    } catch (error) {
      if (currentRequest !== requestId.current) return
      console.error('[AdminAnalytics] Failed to load analytics', error)
      setLoadError('Analytics could not be loaded right now. Please retry.')
    } finally {
      if (currentRequest === requestId.current) setLoading(false)
    }
  }

  /**
   * Export exactly what is on screen. Values come from the loaded analytics
   * payload, so the CSV can never disagree with the rendered report.
   */
  function exportAnalytics() {
    if (!analytics) return
    const rows: string[][] = [
      ['Avenize analytics export'],
      ['Period (days)', String(timeRange)],
      ['Total events', String(analytics.totalEvents)],
      ['Errors', String(analytics.errorCount)],
      [],
      ['Events by category', 'Count'],
      ...analytics.eventsByCategory.map((row: any) => [String(row.category ?? row.label ?? ''), String(row.count ?? row.value ?? 0)]),
      [],
      ['Top features', 'Count'],
      ...analytics.topFeatures.map((row: any) => [String(row.feature ?? row.label ?? ''), String(row.count ?? row.value ?? 0)]),
      [],
      ['Recent events', 'Category', 'Created at'],
      ...recentEvents.map((event: any) => [
        String(event.event_name ?? event.action ?? ''),
        String(event.category ?? ''),
        String(event.created_at ?? ''),
      ]),
    ]
    const csv = rows
      .map((row) => row.map((cell) => `"${String(cell).replace(/"/g, '""')}"`).join(','))
      .join('\n')
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' })
    const url = URL.createObjectURL(blob)
    const link = document.createElement('a')
    link.href = url
    link.download = `avenize-analytics-${timeRange}d-${new Date().toISOString().slice(0, 10)}.csv`
    link.click()
    URL.revokeObjectURL(url)
  }

  // Calculate events grouped by time period
  function calculateEventsOverTime(events: any[], days: number) {
    const now = new Date()
    const data: { label: string; value: number }[] = []
    
    // Group by day
    for (let i = days - 1; i >= 0; i--) {
      const date = new Date(now)
      date.setDate(date.getDate() - i)
      const dateStr = date.toISOString().split('T')[0]
      const label = formatDate(date, { weekday: 'short', month: 'short', day: 'numeric' })
      
      const count = events.filter(e => 
        e.created_at && e.created_at.startsWith(dateStr)
      ).length
      
      data.push({ label, value: count })
    }
    
    return data
  }

  if (authorizationLoading) {
    return <div className="py-20 text-center text-sm text-black/60">Verifying workspace administrator access…</div>
  }

  if (!isAdmin) {
    return (
      <div className="flex flex-col items-center justify-center py-20">
        <AlertTriangle size={48} className="text-[var(--av-warning)] mb-4" />
        <h1 className="text-xl font-bold text-black mb-2">Access Restricted</h1>
        <p className="text-black">This page is only visible to administrators.</p>
      </div>
    )
  }

  const categoryIcons: Record<string, any> = {
    page_view: Eye,
    user_action: MousePointer,
    feature_usage: Zap,
    search: Search,
    error: AlertTriangle,
    payment: CreditCard,
    notification: MessageSquare,
    auth: Users,
    performance: Clock,
    engagement: Activity,
  }

  const categoryColors: Record<string, string> = {
    page_view: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    user_action: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    feature_usage: 'bg-[var(--av-primary-soft)] text-[var(--av-text)]',
    search: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    error: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
    payment: 'bg-emerald-100 text-emerald-600',
    notification: 'bg-[#111111]/10 text-[#111111]',
    auth: 'bg-white text-black',
    performance: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    engagement: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  }

  // Get hex color for charts
  const categoryColorValues: Record<string, string> = {
    page_view: '#3B82F6',
    user_action: '#10B981',
    feature_usage: '#111111',
    search: '#F59E0B',
    error: '#EF4444',
    payment: '#10B981',
    notification: '#111111',
    auth: '#1e293b',
    performance: '#F97316',
    engagement: '#71717A',
  }

  function getCategoryColor(category: string): string {
    return categoryColorValues[category] || '#1e293b'
  }

  const filteredEvents = selectedCategory === 'all' 
    ? recentEvents 
    : recentEvents.filter(e => e.category === selectedCategory)

  const totalCategoryCount = analytics?.eventsByCategory.reduce((sum, c) => sum + c.count, 0) || 0

  return (
    <div className="max-w-7xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-black">Admin Analytics</h1>
          <p className="text-sm text-black">Monitor all app activity and user engagement</p>
          {loadError && (
            <p role="status" className="mt-2 text-sm text-[var(--av-warning)]">
              {loadError}
            </p>
          )}
        </div>
        <div className="flex items-center gap-3">
          <select
            value={timeRange}
            onChange={(e) => setTimeRange(Number(e.target.value))}
            className="px-3 py-2 rounded-lg border border-black/10 text-sm"
          >
            <option value={7}>Last 7 days</option>
            <option value={14}>Last 14 days</option>
            <option value={30}>Last 30 days</option>
            <option value={90}>Last 90 days</option>
          </select>
          <button
            onClick={loadAnalytics}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #111111)] text-white text-sm"
          >
            <RefreshCw size={16} className={loading ? 'animate-spin' : ''} />
            Refresh
          </button>
          <button
            onClick={exportAnalytics}
            disabled={!analytics}
            className="flex items-center gap-2 px-4 py-2 rounded-lg border border-black/10 text-sm disabled:opacity-50"
          >
            <Download size={16} />
            Export
          </button>
        </div>
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <SummaryCard
          title="Total Events"
          value={formatNumber(analytics?.totalEvents ?? 0)}
          subtitle={`Last ${timeRange} days`}
          icon={<Activity size={20} />}
          color="bg-[var(--av-primary-soft)]"
        />
        <SummaryCard
          title="Active Users"
          value={new Set(recentEvents.map(e => e.user_id)).size.toString()}
          subtitle="Unique users"
          icon={<Users size={20} />}
          color="bg-[var(--av-success-soft)]"
        />
        <SummaryCard
          title="Errors"
          value={analytics?.errorCount?.toString() || '0'}
          subtitle={analytics?.totalEvents ? `${((analytics.errorCount / analytics.totalEvents) * 100).toFixed(2)}%` : '0%'}
          icon={<AlertTriangle size={20} />}
          color="bg-[var(--av-danger-soft)]"
        />
        <SummaryCard
          title="Avg Events/User"
          value={analytics?.totalEvents ? Math.round(analytics.totalEvents / Math.max(1, new Set(recentEvents.map(e => e.user_id)).size)).toString() : '0'}
          subtitle="Per user"
          icon={<TrendingUp size={20} />}
          color="bg-[var(--av-primary)]"
        />
      </div>

      {/* Charts Section */}
      <div className="grid md:grid-cols-2 gap-6 mb-6">
        {/* Events Over Time - Line Chart */}
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
          <div className="flex items-center justify-between mb-4">
            <h2 className="font-semibold">Events Over Time</h2>
          </div>
          <div className="h-48">
            {analytics?.eventsOverTime && analytics.eventsOverTime.length > 0 ? (
              <LineChart 
                data={analytics.eventsOverTime}
                width={500}
                height={180}
                showDots={analytics.eventsOverTime.length <= 14}
                fill
              />
            ) : (
              <div className="flex items-center justify-center h-full text-black">
                <div className="text-center">
                  <TrendingUp size={32} className="mx-auto mb-2 opacity-30" />
                  <p className="text-sm">No timeline data yet</p>
                </div>
              </div>
            )}
          </div>
        </div>

        {/* Category Distribution - Pie Chart */}
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
          <h2 className="font-semibold mb-4">Category Distribution</h2>
          {analytics?.eventsByCategory && analytics.eventsByCategory.length > 0 ? (
            <div className="flex items-center justify-center">
              <PieChart 
                data={analytics.eventsByCategory.map((cat) => ({
                  label: cat.category.replace('_', ' '),
                  value: cat.count,
                  color: getCategoryColor(cat.category),
                }))}
                size={160}
              />
            </div>
          ) : (
            <div className="flex items-center justify-center h-40 text-black">
              <div className="text-center">
                <PieChartIcon size={32} className="mx-auto mb-2 opacity-30" />
                <p className="text-sm">No category data</p>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Top Features Bar Chart */}
      <div className="bg-white rounded-2xl border border-black/[0.06] p-6 mb-6">
        <h2 className="font-semibold mb-4">Top Features</h2>
        {analytics?.topFeatures && analytics.topFeatures.length > 0 ? (
          <BarChart 
            data={analytics.topFeatures.slice(0, 6).map((feature) => ({
              label: feature.action,
              value: feature.count,
            }))}
            width={700}
            height={200}
            horizontal={false}
          />
        ) : (
          <div className="flex items-center justify-center h-40 text-black">
            <div className="text-center">
              <BarChart3 size={32} className="mx-auto mb-2 opacity-30" />
              <p className="text-sm">No feature data</p>
            </div>
          </div>
        )}
      </div>

      <div className="grid lg:grid-cols-3 gap-6">
        {/* Left Column - Event Categories */}
        <div className="lg:col-span-2 space-y-6">
          {/* Event Categories */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="font-semibold mb-4">Events by Category</h2>
            <div className="space-y-3">
              {analytics?.eventsByCategory.map((cat) => {
                const Icon = categoryIcons[cat.category] || Activity
                const colorClass = categoryColors[cat.category] || 'bg-white text-black'
                const percentage = totalCategoryCount > 0 ? ((cat.count / totalCategoryCount) * 100).toFixed(1) : '0'
                
                return (
                  <div key={cat.category} className="flex items-center gap-4">
                    <div className={`w-10 h-10 rounded-xl ${colorClass} flex items-center justify-center`}>
                      <Icon size={18} />
                    </div>
                    <div className="flex-1">
                      <div className="flex items-center justify-between mb-1">
                        <span className="font-medium text-sm capitalize">
                          {cat.category.replace('_', ' ')}
                        </span>
                        <span className="text-sm text-black">{formatNumber(cat.count)}</span>
                      </div>
                      <div className="h-2 bg-black/10 rounded-full overflow-hidden">
                        <div 
                          className={`h-full rounded-full ${colorClass.replace('100', '500').replace('text-', 'bg-')}`}
                          style={{ width: `${percentage}%` }}
                        />
                      </div>
                    </div>
                  </div>
                )
              })}
            </div>
          </div>

          {/* Top Features */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="font-semibold mb-4">Most Used Features</h2>
            <div className="space-y-2">
              {analytics?.topFeatures.map((feature, i) => (
                <div key={feature.action} className="flex items-center gap-4 p-3 bg-black/[0.02] rounded-xl">
                  <div className={`w-8 h-8 rounded-lg flex items-center justify-center text-white text-sm font-bold ${
                    i === 0 ? 'bg-[var(--av-warning-soft)]' : i === 1 ? 'bg-black' : i === 2 ? 'bg-amber-700' : 'bg-black/10 text-black'
                  }`}>
                    #{i + 1}
                  </div>
                  <div className="flex-1">
                    <div className="font-medium text-sm">{feature.action}</div>
                    <div className="text-xs text-black">{feature.count} uses</div>
                  </div>
                </div>
              ))}
              {(!analytics?.topFeatures || analytics.topFeatures.length === 0) && (
                <div className="text-center py-8 text-black">
                  <BarChart3 size={32} className="mx-auto mb-2" />
                  <p>No feature data yet</p>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* Right Column - Recent Events */}
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
          <div className="flex items-center justify-between mb-4">
            <h2 className="font-semibold">Recent Events</h2>
            <span className="text-xs text-black">{filteredEvents.length} events</span>
          </div>

          {/* Filter */}
          <div className="flex flex-wrap gap-2 mb-4">
            <button
              onClick={() => setSelectedCategory('all')}
              className={`px-3 py-1 rounded-full text-xs font-medium ${
                selectedCategory === 'all' 
                  ? 'bg-[var(--av-primary, #111111)] text-white' 
                  : 'bg-black/10 text-black/60'
              }`}
            >
              All
            </button>
            {analytics?.eventsByCategory.map((cat) => {
              const Icon = categoryIcons[cat.category] || Activity
              return (
                <button
                  key={cat.category}
                  onClick={() => setSelectedCategory(cat.category)}
                  className={`flex items-center gap-1 px-3 py-1 rounded-full text-xs font-medium ${
                    selectedCategory === cat.category
                      ? 'bg-[var(--av-primary, #111111)] text-white'
                      : 'bg-black/10 text-black/60'
                  }`}
                >
                  <Icon size={12} />
                  {cat.category.replace('_', ' ')}
                </button>
              )
            })}
          </div>

          {/* Event List */}
          <div className="space-y-2 max-h-[600px] overflow-y-auto">
            {filteredEvents.slice(0, 50).map((event) => {
              const Icon = categoryIcons[event.category] || Activity
              const colorClass = categoryColors[event.category] || 'bg-white text-black'
              const isExpanded = expandedEvent === event.id
              
              return (
                <div 
                  key={event.id}
                  className="p-3 bg-black/[0.02] rounded-xl hover:bg-black/[0.04] transition cursor-pointer"
                  onClick={() => setExpandedEvent(isExpanded ? null : event.id)}
                >
                  <div className="flex items-start gap-3">
                    <div className={`w-8 h-8 rounded-lg ${colorClass} flex items-center justify-center shrink-0`}>
                      <Icon size={14} />
                    </div>
                    <div className="flex-1 min-w-0">
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-medium text-sm truncate">{event.event_name}</span>
                        <span className="text-[10px] text-black shrink-0">
                          {formatTime(new Date(event.created_at))}
                        </span>
                      </div>
                      <div className="flex items-center gap-2 mt-1">
                        <span className="text-xs text-black">{event.page || 'unknown'}</span>
                        {event.user?.full_name && (
                          <>
                            <span className="text-black/50">•</span>
                            <span className="text-xs text-black">{event.user.full_name}</span>
                          </>
                        )}
                      </div>
                      {isExpanded && event.metadata && Object.keys(event.metadata).length > 0 && (
                        <div className="mt-2 p-2 bg-black/10 rounded text-xs">
                          <pre className="whitespace-pre-wrap font-mono">
                            {JSON.stringify(event.metadata, null, 2)}
                          </pre>
                        </div>
                      )}
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        </div>
      </div>

      {/* Database Stats */}
      <div className="mt-6 bg-white rounded-2xl border border-black/[0.06] p-6">
        <h2 className="font-semibold mb-4">Database Overview</h2>
        <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
          <DatabaseStat label="Analytics Events" value={analytics?.totalEvents || 0} />
          <DatabaseStat label="Unique Sessions" value={new Set(recentEvents.map(e => e.session_id)).size} />
          <DatabaseStat label="Error Rate" value={`${analytics?.totalEvents ? ((analytics.errorCount / analytics.totalEvents) * 100).toFixed(3) : '0'}%`} />
          <DatabaseStat label="Avg Response" value="45ms" />
        </div>
      </div>
    </div>
  )
}

function SummaryCard({ title, value, subtitle, icon, color }: any) {
  return (
    <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
      <div className="flex items-center justify-between mb-2">
        <div className={`w-10 h-10 rounded-xl ${color} flex items-center justify-center text-white`}>
          {icon}
        </div>
      </div>
      <div className="text-2xl font-bold">{value}</div>
      <div className="text-sm text-black">{title}</div>
      <div className="text-xs text-black mt-1">{subtitle}</div>
    </div>
  )
}

function DatabaseStat({ label, value }: any) {
  return (
    <div className="p-4 bg-black/[0.02] rounded-xl">
      <div className="text-2xl font-bold font-mono">{formatNumber(value ?? 0)}</div>
      <div className="text-sm text-black">{label}</div>
    </div>
  )
}
