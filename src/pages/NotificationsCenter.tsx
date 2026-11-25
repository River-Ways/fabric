import { formatDateTime } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Bell, Check, CheckCheck, Trash2, Clock, FileText,
  DollarSign, Calendar, User, MessageSquare, AlertTriangle,
  Settings, RefreshCw
} from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'

interface Notification {
  id: string
  type: string
  title: string
  message: string
  priority: string
  is_read: boolean
  read_at: string
  link: string
  created_at: string
  icon: string
  color: string
}

const notificationIcons: Record<string, any> = {
  invoice: DollarSign,
  payment: DollarSign,
  leave: Calendar,
  task: FileText,
  mention: MessageSquare,
  reminder: Clock,
  alert: AlertTriangle,
  staff: User,
}

const notificationColors: Record<string, string> = {
  invoice: 'bg-[var(--av-primary-soft)]',
  payment: 'bg-[var(--av-success-soft)]',
  leave: 'bg-[var(--av-primary)]',
  task: 'bg-[var(--av-warning-soft)]',
  mention: 'bg-[#4285F4]',
  reminder: 'bg-cyan-500',
  alert: 'bg-[var(--av-danger-soft)]',
  staff: 'bg-[var(--av-danger-soft)]500',
}

export default function NotificationsCenterPage() {
  const navigate = useNavigate()
  const { staff } = useAuth()
  const [notifications, setNotifications] = useState<Notification[]>([])
  const requestSequence = useRef(0)
  // Full recipient identity: a notification may be addressed by staff_id (a
  // colleague) or user_id (self / auth-identity rows). Keying on the PAIR stops
  // a stale read or mutation from landing after an account switch.
  const recipientId = staff?.id ?? ''
  const recipientKey = `${recipientId}:${staff?.user_id ?? ''}`
  const recipient = staff
    ? (staff.user_id
      ? `staff_id.eq.${staff.id},user_id.eq.${staff.user_id}`
      : `staff_id.eq.${staff.id}`)
    : ''
  const recipientNotificationFilter = recipient
  const activeRecipientId = useRef(recipientKey)
  activeRecipientId.current = recipientKey
  const dataRecipientKey = useRef('')
  const [loading, setLoading] = useState(true)
  const [actionError, setActionError] = useState<string | null>(null)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [filter, setFilter] = useState<'all' | 'unread'>('all')
  const [filterType, setFilterType] = useState<string>('all')

  useEffect(() => {
    dataRecipientKey.current = ''
    void loadNotifications()
    return () => { requestSequence.current += 1 }
  }, [recipientId, staff?.user_id])

  async function loadNotifications() {
    const requestId = ++requestSequence.current
    if (!staff?.id) {
      setNotifications([])
      setLoadError(null)
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)

    try {
      const { data, error } = await supabase
        .from('notifications')
        .select('*')
        .or(recipient)
        .order('created_at', { ascending: false })
        .limit(100)

      if (requestId !== requestSequence.current || activeRecipientId.current !== recipientKey) return
      if (error) throw error
      dataRecipientKey.current = recipientKey
      setNotifications(data || [])
    } catch (e) {
      if (requestId !== requestSequence.current || activeRecipientId.current !== recipientKey) return
      console.error('Failed to load:', e)
      dataRecipientKey.current = ''
      setNotifications([])
      setLoadError('Notifications could not be loaded. Please try again.')
    } finally {
      if (requestId === requestSequence.current && activeRecipientId.current === recipientKey) setLoading(false)
    }
  }

  // Mutations must only target notifications currently visible to this identity.
  // Database RLS remains the authoritative authorization boundary.
  async function markAsRead(id: string) {
    if (!staff?.id || !recipientNotifications.some(n => n.id === id && !n.is_read)) return
    const { error } = await supabase
      .from('notifications')
      .update({ is_read: true, read_at: new Date().toISOString() })
      .eq('id', id)
      .or(recipientNotificationFilter)
    if (activeRecipientId.current !== recipientKey) return
    if (error) {
      console.error('Failed to mark as read:', error)
      setActionError('That notification could not be marked as read — please try again.')
      return
    }
    setActionError(null)
    void loadNotifications()
  }

  async function markAllAsRead() {
    if (!staff?.id) return
    const unreadIds = recipientNotifications.filter(n => !n.is_read).map(n => n.id)
    if (unreadIds.length === 0) return
    const { error } = await supabase
      .from('notifications')
      .update({ is_read: true, read_at: new Date().toISOString() })
      .in('id', unreadIds)
      .eq('is_read', false)
      .or(recipientNotificationFilter)
    if (activeRecipientId.current !== recipientKey) return
    if (error) {
      console.error('Failed to mark loaded notifications as read:', error)
      setActionError('Notifications could not be marked as read — please try again.')
      return
    }
    setActionError(null)
    void loadNotifications()
  }

  async function deleteNotification(id: string) {
    if (!staff?.id || !recipientNotifications.some(n => n.id === id)) return
    const { error } = await supabase.from('notifications').delete().eq('id', id).or(recipientNotificationFilter)
    if (activeRecipientId.current !== recipientKey) return
    if (error) {
      console.error('Failed to delete:', error)
      setActionError('That notification could not be removed — please try again.')
      return
    }
    setActionError(null)
    void loadNotifications()
  }

  const recipientNotifications = dataRecipientKey.current === recipientKey ? notifications : []
  const filteredNotifications = recipientNotifications.filter(n => {
    if (filter === 'unread' && n.is_read) return false
    if (filterType !== 'all' && n.type !== filterType) return false
    return true
  })

  const unreadCount = recipientNotifications.filter(n => !n.is_read).length
  const types = [...new Set(recipientNotifications.map(n => n.type))]

  return (
    <div className="max-w-4xl mx-auto pb-20">
      {actionError && (
        <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-4 py-3 text-sm text-[var(--av-danger)]">
          {actionError}
        </div>
      )}
      {loadError && (
        <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-4 py-3 text-sm text-[var(--av-danger)]">
          {loadError}
          <button type="button" onClick={() => void loadNotifications()} className="ml-3 underline">Retry</button>
        </div>
      )}
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <Bell size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Notifications</h1>
            <p className="text-sm text-black">
              {loading ? 'Checking for updates…' : loadError ? 'Inbox unavailable' : !recipientId ? 'Account not available' : unreadCount > 0 ? `${unreadCount} unread` : 'All caught up!'}
            </p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          {unreadCount > 0 && (
            <button
              onClick={markAllAsRead}
              className="flex items-center gap-2 px-3 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
            >
              <CheckCheck size={16} />
              Mark loaded read
            </button>
          )}
          <button
            onClick={() => navigate('/app/notifications')}
            aria-label="Notification preferences"
            title="Notification preferences"
            className="p-2 rounded-lg hover:bg-black/10"
          >
            <Settings size={20} className="text-black" />
          </button>
        </div>
      </div>

      {/* Filters */}
      <div className="flex flex-wrap gap-2 mb-6">
        <button
          onClick={() => setFilter('all')}
          className={`px-4 py-2 rounded-lg text-sm font-medium ${
            filter === 'all' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-white border border-black/10'
          }`}
        >
          All
        </button>
        <button
          onClick={() => setFilter('unread')}
          className={`px-4 py-2 rounded-lg text-sm font-medium ${
            filter === 'unread' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-white border border-black/10'
          }`}
        >
          Unread {unreadCount > 0 && `(${unreadCount})`}
        </button>
        <div className="h-8 w-px bg-black/10" />
        {types.map(type => (
          <button
            key={type}
            onClick={() => setFilterType(filterType === type ? 'all' : type)}
            className={`px-4 py-2 rounded-lg text-sm font-medium capitalize ${
              filterType === type ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-white border border-black/10'
            }`}
          >
            {type}
          </button>
        ))}
      </div>

      {/* Notifications List */}
      <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
        {loading ? (
          <div className="p-12 text-center text-black">
            <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
            Loading...
          </div>
        ) : !recipientId ? (
          <div className="p-12 text-center text-black">
            <AlertTriangle size={32} className="mx-auto mb-3 text-[var(--av-danger)]" />
            <p className="font-medium mb-2">Notifications aren't available</p>
            <p className="text-sm">Sign in to an account to view your notifications.</p>
          </div>
        ) : loadError ? (
          <div className="p-12 text-center text-black" role="alert">
            <AlertTriangle size={32} className="mx-auto mb-3 text-[var(--av-danger)]" />
            <p className="font-medium mb-2">Notifications couldn’t load</p>
            <p className="text-sm mb-4">{loadError}</p>
            <button type="button" onClick={() => void loadNotifications()} className="inline-flex items-center gap-2 rounded-lg border border-black/10 px-4 py-2 text-sm font-medium hover:bg-black/5">
              <RefreshCw size={16} /> Try again
            </button>
          </div>
        ) : filteredNotifications.length === 0 ? (
          <div className="p-12 text-center text-black">
            <Bell size={48} className="mx-auto mb-4 text-black/50" />
            <p className="font-medium mb-2">No notifications</p>
            <p className="text-sm">You're all caught up!</p>
          </div>
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {filteredNotifications.map(notification => {
              const Icon = notificationIcons[notification.type] || Bell
              const color = notificationColors[notification.type] || 'bg-white0'

              return (
                <div
                  key={notification.id}
                  className={`p-4 hover:bg-black/10 transition ${
                    !notification.is_read ? 'bg-[var(--av-primary-soft)]/50' : ''
                  }`}
                >
                  <div className="flex items-start gap-4">
                    <div className={`w-10 h-10 rounded-lg ${color} flex items-center justify-center shrink-0`}>
                      <Icon size={18} className="text-white" />
                    </div>
                    <div className="flex-1 min-w-0">
                      <div className="flex items-center gap-2 mb-1">
                        <span className={`font-medium ${!notification.is_read ? 'text-black' : 'text-black/70'}`}>
                          {notification.title}
                        </span>
                        {!notification.is_read && (
                          <span className="w-2 h-2 rounded-full bg-[var(--av-primary-soft)]" />
                        )}
                      </div>
                      {notification.message && (
                        <p className="text-sm text-black/60 line-clamp-2">{notification.message}</p>
                      )}
                      <div className="flex items-center gap-2 mt-2 text-xs text-black">
                        <Clock size={12} />
                        {formatDateTime(new Date(notification.created_at))}
                      </div>
                    </div>
                    <div className="flex items-center gap-1 shrink-0">
                      {!notification.is_read && (
                        <button
                          onClick={() => markAsRead(notification.id)}
                          className="p-2 hover:bg-black/10 rounded-lg"
                          title="Mark as read"
                        >
                          <Check size={16} className="text-black" />
                        </button>
                      )}
                      <button
                        onClick={() => deleteNotification(notification.id)}
                        className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg"
                        title="Delete"
                      >
                        <Trash2 size={16} className="text-[var(--av-danger)]" />
                      </button>
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </div>
    </div>
  )
}

// ============================================
// NOTIFICATION BADGE COMPONENT
// For header use
// ============================================

export function NotificationBadge({ className = '' }: { className?: string }) {
  const { staff } = useAuth()
  const [unreadCount, setUnreadCount] = useState(0)
  // Key the count to the full recipient identity so a count fetched for a
  // previous account can never render, even for one frame.
  const recipientId = staff?.id ?? ''
  const recipientKey = `${recipientId}:${staff?.user_id ?? ''}`
  const activeRecipientKey = useRef(recipientKey)
  activeRecipientKey.current = recipientKey
  const dataRecipientKey = useRef('')

  useEffect(() => {
    let active = true
    // Never show the previous account's unread count while switching identities.
    dataRecipientKey.current = ''
    setUnreadCount(0)
    if (!recipientId) {
      setUnreadCount(0)
      return
    }

    const staffId = recipientId
    const userId = staff?.user_id
    let latestCountRequest = 0
    const loadCount = async () => {
      const requestId = ++latestCountRequest
      const recipient = userId
        ? `staff_id.eq.${staffId},user_id.eq.${userId}`
        : `staff_id.eq.${staffId}`
      const { count, error } = await supabase
        .from('notifications')
        .select('id', { count: 'exact', head: true })
        .or(recipient)
        .eq('is_read', false)
      if (!active || requestId !== latestCountRequest || activeRecipientKey.current !== recipientKey) return
      if (error) {
        dataRecipientKey.current = ''
        console.error('Failed to load notification badge count:', error)
        return
      }
      dataRecipientKey.current = recipientKey
      setUnreadCount(count ?? 0)
    }

    void loadCount()

    // A recipient may be addressed by staff_id or user_id.
    const channels = [`staff_id=eq.${staffId}`, ...(userId ? [`user_id=eq.${userId}`] : [])]
      .map((filter, index) => supabase
        .channel(`notification_badge_${staffId}_${index}`)
        .on('postgres_changes', {
          event: '*',
          schema: 'public',
          table: 'notifications',
          filter,
        }, () => { void loadCount() })
        .subscribe())

    return () => {
      active = false
      channels.forEach(channel => { void supabase.removeChannel(channel) })
    }
  }, [recipientId, staff?.user_id])

  if (dataRecipientKey.current !== recipientKey || unreadCount === 0) return null

  return (
    <div className={`relative ${className}`}>
      <div className="absolute -top-1 -right-1 w-5 h-5 bg-[var(--av-danger-soft)] rounded-full flex items-center justify-center">
        <span className="text-[10px] text-white font-bold">
          {unreadCount > 9 ? '9+' : unreadCount}
        </span>
      </div>
    </div>
  )
}

// ============================================
// IN-APP NOTIFICATION TOAST
// ============================================

export function useNotifications() {
  const { staff } = useAuth()

  async function showNotification(notification: {
    type: string
    title: string
    message?: string
    priority?: string
    link?: string
  }) {
    if (!staff?.id) return

    // Best-effort by contract: every caller uses this as a fire-and-forget
    // side channel, so a failure must not surface as an error in the caller's
    // flow. Supabase resolves with { error } instead of throwing, so inspect it
    // rather than relying on a catch that can never run.
    const { error } = await supabase.from('notifications').insert({
      staff_id: staff.id,
      business_id: staff.business_id,
      type: notification.type,
      title: notification.title,
      message: notification.message,
      priority: notification.priority || 'normal',
      link: notification.link,
    })
    if (error) console.error('Failed to show notification:', error)
  }

  return { showNotification }
}
