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
  const [notificationsOwner, setNotificationsOwner] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [loadError, setLoadError] = useState(false)
  const dropdownRef = useRef<HTMLDivElement>(null)
  // Render only data belonging to the active recipient. Effect cleanup
  // invalidates outstanding fetches before starting the next recipient's load.
  const activeRecipientKey = staff?.id ? `${staff.id}:${staff.user_id ?? ''}` : null
  const requestVersionRef = useRef(0)

  const loadNotifications = useCallback(async () => {
    const requestVersion = ++requestVersionRef.current
    if (!staff?.id) {
      setNotifications([])
      setNotificationsOwner(null)
      setLoadError(false)
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(false)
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

      if (requestVersion !== requestVersionRef.current) return
      if (error) {
        console.error('Failed to load notifications:', error)
        setLoadError(true)
      } else {
        setNotifications(prioritise((data ?? []) as Notification[]))
        setNotificationsOwner(activeRecipientKey)
      }
    } catch (err) {
      if (requestVersion !== requestVersionRef.current) return
      console.error('Failed to load notifications:', err)
      setLoadError(true)
    }
    setLoading(false)
  }, [staff?.id, staff?.user_id])

  useEffect(() => {
    setNotifications([])
    setNotificationsOwner(null)
    setLoading(false)
    setLoadError(false)
    void loadNotifications()
    return () => { requestVersionRef.current += 1 }
  }, [loadNotifications])

  useEffect(() => {
    if (!staff?.id) return
    const channel = supabase
      .channel(`notifications:realtime:${Math.random().toString(36).slice(2)}`)
      .on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'notifications',
      }, () => {
        void loadNotifications()
      })
      .subscribe()

    return () => {
      supabase.removeChannel(channel)
    }
  }, [staff?.id, staff?.user_id, loadNotifications])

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

  // Roll back optimistic changes on both Supabase response errors and thrown
  // network failures. Never apply a late rollback to a newer recipient session.
  const markAsRead = useCallback(async (id: string) => {
    const recipientRequestVersion = requestVersionRef.current
    const wasUnread = notifications.some((n) => n.id === id && !n.is_read)
    if (!wasUnread) return
    setNotifications((prev) => prioritise(prev.map((n) => (n.id === id ? { ...n, is_read: true } : n))))
    try {
      const { error } = await supabase
        .from('notifications')
        .update({ is_read: true, read_at: new Date().toISOString() })
        .eq('id', id)
      if (error) throw error
    } catch (error) {
      console.error('Failed to mark notification as read:', error)
      if (recipientRequestVersion === requestVersionRef.current) {
        setNotifications((prev) => prioritise(prev.map((n) => (n.id === id ? { ...n, is_read: false } : n))))
      }
    }
  }, [notifications])

  const markAllAsRead = useCallback(async () => {
    const recipientRequestVersion = requestVersionRef.current
    const unreadIds = notifications.filter((n) => !n.is_read).map((n) => n.id)
    if (unreadIds.length === 0) return
    setNotifications((prev) => prioritise(prev.map((n) => (
      unreadIds.includes(n.id) ? { ...n, is_read: true } : n
    ))))
    try {
      const { error } = await supabase
        .from('notifications')
        .update({ is_read: true, read_at: new Date().toISOString() })
        .in('id', unreadIds)
      if (error) throw error
    } catch (error) {
      console.error('Failed to mark all as read:', error)
      if (recipientRequestVersion === requestVersionRef.current) {
        setNotifications((prev) => prioritise(prev.map((n) => (
          unreadIds.includes(n.id) ? { ...n, is_read: false } : n
        ))))
      }
    }
  }, [notifications])

  const dismissNotification = useCallback(async (id: string) => {
    const recipientRequestVersion = requestVersionRef.current
    const previous = notifications
    setNotifications((prev) => prev.filter((n) => n.id !== id))
    try {
      const { error } = await supabase.from('notifications').delete().eq('id', id)
      if (error) throw error
    } catch (error) {
      console.error('Failed to dismiss notification:', error)
      if (recipientRequestVersion === requestVersionRef.current) {
        const removed = previous.find((n) => n.id === id)
        if (removed) {
          setNotifications((prev) => prev.some((n) => n.id === id)
            ? prev
            : prioritise([...prev, removed]))
        }
      }
    }
  }, [notifications])

  // Never render cached rows from a different account, even for one render
  // before the identity-change effect clears the underlying state.
  const visibleNotifications = notificationsOwner === activeRecipientKey ? notifications : []
  const unreadCount = visibleNotifications.filter((n) => !n.is_read).length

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
              <div className="p-6 text-center" role="alert">
                <AlertCircle size={28} className="text-[var(--av-danger)] mx-auto mb-2" />
                <p className="text-sm text-black">Notifications could not be loaded.</p>
                <button type="button" onClick={() => void loadNotifications()} className="mt-3 text-sm font-medium text-[var(--av-primary)] hover:underline">Try again</button>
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
                // Notification links originate from persisted data. Only allow
                // internal application paths; never navigate to external or
                // executable schemes supplied by a notification record.
                const safeLink = notification.link?.startsWith('/app/')
                  && !notification.link.startsWith('//')
                  && !notification.link.includes('\\')
                  && !/[\u0000-\u001f]/.test(notification.link)
                  ? notification.link
                  : null
                return safeLink ? (
                  <Link key={notification.id} to={safeLink} className={`flex gap-3 p-4 hover:bg-black/5 transition-colors cursor-pointer ${!notification.is_read ? 'bg-[var(--av-primary-soft)]/50' : ''}`} onClick={() => markAsRead(notification.id)}>{notifContent}</Link>
                ) : (
                  <div key={notification.id} className={`flex gap-3 p-4 hover:bg-black/5 transition-colors cursor-pointer ${!notification.is_read ? 'bg-[var(--av-primary-soft)]/50' : ''}`} onClick={() => markAsRead(notification.id)}>{notifContent}</div>
                )
              })
            )}
          </div>

          {visibleNotifications.length > 0 && (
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
