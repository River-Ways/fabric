import { useState, useEffect, useRef, useCallback } from 'react'
import { Bell, X, Check, MessageSquare, Calendar, AlertCircle, User, DollarSign, BellOff, Sparkles } from 'lucide-react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'

interface Notification {
  id: string
  type: string
  title: string
  message: string | null
  link: string | null
  is_read: boolean
  created_at: string
}

const NOTIFICATION_ICONS: Record<string, typeof Bell> = {
  chat_message: MessageSquare,
  meeting: Calendar,
  reminder: Calendar,
  task_assigned: Check,
  task_due: AlertCircle,
  task_completed: Check,
  invoice_paid: DollarSign,
  invoice_overdue: AlertCircle,
  payment: DollarSign,
  leave_approved: Check,
  leave_rejected: AlertCircle,
  mention: User,
  comment: MessageSquare,
  system: AlertCircle,
  achievement: Check,
  intelligence: Sparkles,
}

const NOTIFICATION_COLORS: Record<string, string> = {
  chat_message: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  meeting: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  reminder: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  task_assigned: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  task_due: 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]',
  task_completed: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  invoice_paid: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  invoice_overdue: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]',
  payment: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  leave_approved: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  leave_rejected: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]',
  mention: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  comment: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  system: 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]',
  achievement: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  intelligence: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
}

function getIcon(type: string) {
  return NOTIFICATION_ICONS[type] || Bell
}

function getColor(type: string) {
  return NOTIFICATION_COLORS[type] || 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]'
}

// §Z intelligent notification priority. Higher weight = surfaced first.
// Critical (money/blocking) > warning (time-sensitive) > info > social/celebration.
const NOTIFICATION_PRIORITY: Record<string, number> = {
  invoice_overdue: 100,
  task_due: 90,
  leave_rejected: 80,
  payment: 70,
  reminder: 60,
  meeting: 55,
  task_assigned: 50,
  mention: 45,
  comment: 40,
  chat_message: 35,
  intelligence: 30,
  system: 25,
  leave_approved: 20,
  task_completed: 15,
  invoice_paid: 15,
  achievement: 10,
}
const PRIORITY_DEFAULT = 30

function prioritise(list: Notification[]): Notification[] {
  return [...list].sort((a, b) => {
    if (a.is_read !== b.is_read) return a.is_read ? 1 : -1
    const pa = NOTIFICATION_PRIORITY[a.type] ?? PRIORITY_DEFAULT
    const pb = NOTIFICATION_PRIORITY[b.type] ?? PRIORITY_DEFAULT
    if (pa !== pb) return pb - pa
    return new Date(b.created_at).getTime() - new Date(a.created_at).getTime()
  })
}

export default function NotificationBell() {
  const { staff } = useAuth()
  const [isOpen, setIsOpen] = useState(false)
  const [notifications, setNotifications] = useState<Notification[]>([])
  const [loading, setLoading] = useState(false)
  const [loadError, setLoadError] = useState(false)
  // Owner of the rows currently in state, so cached rows from a previous
  // account can never render, even for the one render before the
  // identity-change effect clears them.
  const [notificationsOwner, setNotificationsOwner] = useState<string | null>(null)
  const activeRecipientKey = staff?.id ? `${staff.id}:${staff.user_id ?? ''}` : null
  const requestVersion = useRef(0)
  const dropdownRef = useRef<HTMLDivElement>(null)
  const loadNotificationsRef = useRef<() => void>(() => {})

  const loadNotifications = useCallback(async () => {
    const version = ++requestVersion.current
    if (!staff?.id) {
      setNotifications([])
      setNotificationsOwner(null)
      setLoadError(false)
      setLoading(false)
      return
    }
    setLoadError(false)
    setLoading(true)
    try {
      // Recipient-scoped, not business-wide. RLS (notifications_recipient_read)
      // only exposes rows addressed to this caller, and the two disjuncts below
      // are the two addressing styles in use: staff_id for colleagues, user_id
      // for self / auth-identity rows. A business-wide filter would both widen
      // the request beyond what RLS returns and invite the leak this closed.
      const recipient = staff.user_id
        ? `staff_id.eq.${staff.id},user_id.eq.${staff.user_id}`
        : `staff_id.eq.${staff.id}`
      const { data, error } = await supabase
        .from('notifications')
        .select('id, type, title, message, link, is_read, created_at')
        .or(recipient)
        .order('created_at', { ascending: false })
        .limit(20)

      if (error) {
        if (version !== requestVersion.current) return
        console.error('Failed to load notifications:', error)
        setLoadError(true)
        setNotifications([])
        setNotificationsOwner(null)
      } else {
        if (version !== requestVersion.current) return
        setNotifications(prioritise((data ?? []) as Notification[]))
        setNotificationsOwner(activeRecipientKey)
      }
    } catch (err) {
      if (version !== requestVersion.current) return
      console.error('Failed to load notifications:', err)
      setLoadError(true)
      setNotifications([])
    }
    if (version === requestVersion.current) setLoading(false)
  }, [staff?.id, staff?.user_id])

  loadNotificationsRef.current = loadNotifications

  useEffect(() => {
    // Invalidate pending reads immediately when the recipient changes,
    // before an older request can paint the previous account's inbox.
    ++requestVersion.current
    setNotifications([])
    setNotificationsOwner(null)
    setLoadError(false)
    void loadNotifications()
    return () => { ++requestVersion.current }
  }, [loadNotifications])

  useEffect(() => {
    if (!staff?.id) return
    // Avoid subscribing to every tenant's notification inserts. Each
    // subscription is scoped to one recipient addressing style; database RLS
    // remains authoritative for both delivery and subsequent reads.
    let channel = supabase
      // Per-mount suffix is REQUIRED: Shell mounts the bell twice (desktop +
      // mobile headers) and Tailwind only hides one. supabase-js dedupes by
      // channel name, so a shared name returns the already-subscribed channel
      // and the second .on() throws "cannot add callbacks after subscribe()".
      .channel(`notifications:recipient:${staff.id}:${staff.user_id ?? 'staff'}:${Math.random().toString(36).slice(2)}`)
      .on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'notifications',
        filter: `staff_id=eq.${staff.id}`,
      }, () => {
        loadNotificationsRef.current()
      })

    if (staff.user_id) {
      channel = channel.on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'notifications',
        filter: `user_id=eq.${staff.user_id}`,
      }, () => {
        loadNotificationsRef.current()
      })
    }

    channel.subscribe()
    return () => {
      void supabase.removeChannel(channel)
    }
  }, [staff?.id, staff?.user_id])

  useEffect(() => {
    const handleClickOutside = (event: MouseEvent) => {
      if (dropdownRef.current && !dropdownRef.current.contains(event.target as Node)) {
        setIsOpen(false)
      }
    }
    if (isOpen) document.addEventListener('mousedown', handleClickOutside)
    return () => document.removeEventListener('mousedown', handleClickOutside)
  }, [isOpen])

  useEffect(() => {
    const handleEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setIsOpen(false)
    }
    if (isOpen) document.addEventListener('keydown', handleEscape)
    return () => document.removeEventListener('keydown', handleEscape)
  }, [isOpen])

  // Every mutation is constrained to the active recipient as well as the row ID.
  // RLS remains the authorization boundary; these filters prevent accidental
  // cross-account writes and stale optimistic rollbacks during account switches.
  const recipientFilter = staff?.id
    ? (staff.user_id
      ? `staff_id.eq.${staff.id},user_id.eq.${staff.user_id}`
      : `staff_id.eq.${staff.id}`)
    : null

  const markAsRead = useCallback(async (id: string) => {
    if (!recipientFilter) return
    // Clicking an already-read row must not write again (it is a navigation,
    // not a state change). Only consider rows owned by the active recipient.
    const ownedRows = notificationsOwner === activeRecipientKey ? notifications : []
    if (!ownedRows.some((n) => n.id === id && !n.is_read)) return
    const version = requestVersion.current
    setNotifications((prev) => prioritise(prev.map((n) => (n.id === id ? { ...n, is_read: true } : n))))
    try {
      const { error } = await supabase
        .from('notifications')
        .update({ is_read: true, read_at: new Date().toISOString() })
        .eq('id', id)
        .or(recipientFilter)
      if (error) throw error
    } catch (error) {
      console.error('Failed to mark notification as read:', error)
      if (version === requestVersion.current) {
        setNotifications((prev) => prioritise(prev.map((n) => (n.id === id ? { ...n, is_read: false } : n))))
      }
    }
  }, [recipientFilter, notifications, notificationsOwner, activeRecipientKey])

  const markAllAsRead = useCallback(async () => {
    if (!recipientFilter) return
    const unreadIds = notifications.filter((n) => !n.is_read).map((n) => n.id)
    if (unreadIds.length === 0) return
    const version = requestVersion.current
    const previous = notifications
    setNotifications((prev) => prioritise(prev.map((n) => ({ ...n, is_read: true }))))
    try {
      const { error } = await supabase
        .from('notifications')
        .update({ is_read: true, read_at: new Date().toISOString() })
        .in('id', unreadIds)
        .or(recipientFilter)
      if (error) throw error
    } catch (error) {
      console.error('Failed to mark all as read:', error)
      if (version === requestVersion.current) setNotifications(previous)
    }
  }, [notifications, recipientFilter])

  const dismissNotification = useCallback(async (id: string) => {
    if (!recipientFilter) return
    const version = requestVersion.current
    const previous = notifications
    setNotifications((prev) => prev.filter((n) => n.id !== id))
    try {
      const { error } = await supabase.from('notifications').delete().eq('id', id).or(recipientFilter)
      if (error) throw error
    } catch (error) {
      console.error('Failed to dismiss notification:', error)
      if (version === requestVersion.current) setNotifications(previous)
    }
  }, [notifications, recipientFilter])

  // Never render another account's cached rows.
  const visibleNotifications = notificationsOwner === activeRecipientKey ? notifications : []
  const unreadCount = visibleNotifications.filter((n) => !n.is_read).length

  // notification.link is database-supplied. Only a same-origin application
  // route may be followed: an absolute URL (or a protocol-relative //host) must
  // never become a <Link>, or a crafted notification could navigate a user off
  // Avenize. Rejected links render as plain, non-navigating rows.
  const isInternalLink = (link: string | null | undefined): link is string =>
    !!link && link.startsWith('/') && !link.startsWith('//')

  const formatTime = (dateStr: string) => {
    const date = new Date(dateStr)
    const now = new Date()
    const diff = now.getTime() - date.getTime()
    const minutes = Math.floor(diff / 60000)
    const hours = Math.floor(diff / 3600000)
    const days = Math.floor(diff / 86400000)
    if (minutes < 1) return 'Just now'
    if (minutes < 60) return `${minutes}m ago`
    if (hours < 24) return `${hours}h ago`
    return `${days}d ago`
  }

  return (
    <div className="relative" ref={dropdownRef}>
      <button
        onClick={() => setIsOpen(!isOpen)}
        className="relative p-2 rounded-xl hover:bg-black/10 transition-colors"
        aria-label={`Notifications${unreadCount > 0 ? ` (${unreadCount} unread)` : ''}`}
      >
        <Bell size={20} className="text-black/60" />
        {unreadCount > 0 && (
          <span className="absolute -top-0.5 -right-0.5 w-5 h-5 bg-[var(--av-danger)] text-white text-xs font-medium rounded-full flex items-center justify-center">
            {unreadCount > 9 ? '9+' : unreadCount}
          </span>
        )}
      </button>

      {isOpen && (
        <div className="absolute right-0 mt-2 w-80 bg-white rounded-2xl shadow-2xl border border-black/5 z-50 animate-scale-in overflow-hidden">
          <div className="flex items-center justify-between px-4 py-3 border-b border-black/5">
            <h3 className="font-semibold text-black">Notifications</h3>
            <div className="flex items-center gap-2">
              {unreadCount > 0 && (
                <button onClick={markAllAsRead} className="text-xs text-[var(--av-primary)] hover:text-[var(--av-primary)] font-medium">Mark all read</button>
              )}
              <button onClick={() => setIsOpen(false)} className="p-1 rounded-lg hover:bg-black/5"><X size={16} className="text-black/40" /></button>
            </div>
          </div>

          <div className="max-h-96 overflow-y-auto">
            {loading ? (
              <div className="p-8 text-center">
                <div className="w-8 h-8 border-2 border-[var(--av-primary-soft)] border-t-[var(--av-primary)] rounded-full animate-spin mx-auto" />
              </div>
            ) : loadError ? (
              <div className="p-8 text-center" role="alert">
                <p className="text-sm text-black/70">Notifications could not be loaded.</p>
                <button type="button" onClick={() => void loadNotifications()} className="mt-3 text-sm text-[var(--av-primary)] font-medium">Try again</button>
              </div>
            ) : visibleNotifications.length === 0 ? (
              <div className="p-8 text-center">
                <BellOff size={32} className="text-black/20 mx-auto mb-2" />
                <p className="text-sm text-black/50">No notifications yet</p>
                <p className="text-xs text-black/30 mt-1">You'll see meeting invites, task assignments, and payment updates here.</p>
              </div>
            ) : (
              visibleNotifications.map((notification) => {
                const Icon = getIcon(notification.type)
                const colorClass = getColor(notification.type)
                const notifContent = (
                  <>
                    <div className={`p-2 rounded-xl ${colorClass}`}><Icon size={16} /></div>
                    <div className="flex-1 min-w-0">
                      <div className="flex items-start justify-between gap-2">
                        <p className="text-sm font-medium text-black truncate">{notification.title}</p>
                        {!notification.is_read && <span className="w-2 h-2 bg-[var(--av-primary)] rounded-full flex-shrink-0 mt-1.5" />}
                      </div>
                      {notification.message && <p className="text-xs text-black/50 line-clamp-2 mt-0.5">{notification.message}</p>}
                      <p className="text-xs text-black/30 mt-1">{formatTime(notification.created_at)}</p>
                    </div>
                    <button onClick={(e) => { e.stopPropagation(); dismissNotification(notification.id) }} className="p-1 rounded hover:bg-black/10 opacity-0 group-hover:opacity-100 transition-opacity"><X size={14} className="text-black/30" /></button>
                  </>
                )
                return isInternalLink(notification.link) ? (
                  <Link key={notification.id} to={notification.link} className={`flex gap-3 p-4 hover:bg-black/5 transition-colors cursor-pointer ${!notification.is_read ? 'bg-[var(--av-primary-soft)]/50' : ''}`} onClick={() => markAsRead(notification.id)}>{notifContent}</Link>
                ) : (
                  <div key={notification.id} className={`flex gap-3 p-4 hover:bg-black/5 transition-colors cursor-pointer ${!notification.is_read ? 'bg-[var(--av-primary-soft)]/50' : ''}`} onClick={() => markAsRead(notification.id)}>{notifContent}</div>
                )
              })
            )}
          </div>

          {notifications.length > 0 && (
            <div className="px-4 py-3 border-t border-black/5 text-center">
              <Link to="/app/notifications" className="text-sm text-[var(--av-primary)] hover:text-[var(--av-primary)] font-medium">View all notifications</Link>
            </div>
          )}
        </div>
      )}

      <style>{`@keyframes scale-in { from { transform: scale(0.95); opacity: 0; } to { transform: scale(1); opacity: 1; } } .animate-scale-in { animation: scale-in 0.15s cubic-bezier(0.2, 0, 0, 1); }`}</style>
    </div>
  )
}
