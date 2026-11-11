import { formatDate } from '../lib/format'
import { useState, useEffect } from 'react'
import {
  Megaphone, Plus, Pin, AlertTriangle, Info, AlertCircle, RefreshCw,
  Eye, Trash2, Edit2, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { Avatar } from '../components/ImageComponents'

interface Announcement {
  id: string
  title: string
  content: string
  priority: 'low' | 'normal' | 'high' | 'urgent'
  target_type: 'all' | 'department' | 'team' | 'role' | 'individual'
  target_ids: string[]
  is_pinned: boolean
  is_dismissible: boolean
  start_date: string
  end_date: string | null
  status: 'draft' | 'active' | 'archived'
  view_count: number
  author: any
  created_at: string
  views?: { viewed_at: string; dismissed: boolean }[]
}

interface UserAnnouncement extends Announcement {
  is_viewed: boolean
  is_dismissed: boolean
}

export default function AnnouncementsPage() {
  const { staff } = useAuth()
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const [announcements, setAnnouncements] = useState<Announcement[]>([])
  const [userAnnouncements, setUserAnnouncements] = useState<UserAnnouncement[]>([])
  const [loading, setLoading] = useState(true)
  const [showModal, setShowModal] = useState(false)
  const [editing, setEditing] = useState<Announcement | null>(null)
  const [filter, setFilter] = useState<'all' | 'active' | 'draft'>('active')

  useEffect(() => {
    loadData()
  }, [staff?.business_id, staff?.id])

  async function loadData() {
    if (!staff?.business_id) return
    setLoading(true)

    try {
      // Load announcements
      const { data: anns } = await supabase
        .from('announcements')
        .select('*, author:staff(full_name, email, avatar_url)')
        .eq('business_id', staff.business_id)
        .order('is_pinned', { ascending: false })
        .order('created_at', { ascending: false })

      // Load user's view history
      const { data: views } = await supabase
        .from('announcement_views')
        .select('*')
        .eq('staff_id', staff.id)

      const viewMap = new Map(views?.map(v => [v.announcement_id, v]) || [])

      // Combine with view status
      const userAnns: UserAnnouncement[] = (anns || []).map(a => {
        const view = viewMap.get(a.id)
        return {
          ...a,
          is_viewed: !!view,
          is_dismissed: view?.dismissed || false,
        }
      })

      if (isAdmin) {
        setAnnouncements(anns || [])
      }
      setUserAnnouncements(userAnns)
    } catch (e) {
      console.error('Failed to load announcements:', e)
    } finally {
      setLoading(false)
    }
  }

  async function handleCreate(data: Partial<Announcement>) {
    if (!staff?.business_id) return

    try {
      if (editing) {
        const { error } = await supabase.from('announcements').update(data).eq('id', editing.id)
        if (error) throw error
      } else {
        // business_id / author_id / status are derived server-side by the
        // insert trigger and cannot be client-assigned.
        const { error } = await supabase.from('announcements').insert({ ...data })
        if (error) throw error
      }
      setShowModal(false)
      setEditing(null)
      loadData()
    } catch (e) {
      alert('Failed to save announcement: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleDelete(id: string) {
    if (!confirm('Delete this announcement?')) return

    try {
      const { error } = await supabase.from('announcements').delete().eq('id', id)
      if (error) throw error
      loadData()
    } catch (e) {
      alert('Failed to delete: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleTogglePin(ann: Announcement) {
    try {
      const { error } = await supabase.from('announcements').update({ is_pinned: !ann.is_pinned }).eq('id', ann.id)
      if (error) throw error
      loadData()
    } catch (e) {
      alert('Failed to toggle pin: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleDismiss(announcementId: string) {
    try {
      const { error } = await supabase.from('announcement_views').upsert({
        announcement_id: announcementId,
        staff_id: staff?.id,
        dismissed: true,
        dismissed_at: new Date().toISOString(),
      }, {
        onConflict: 'announcement_id,staff_id',
      })
      if (error) throw error
      loadData()
    } catch (e) {
      console.error('Failed to dismiss:', e)
      alert('That announcement could not be dismissed — please try again.')
    }
  }

  async function handleMarkViewed(announcementId: string) {
    try {
      // View counting is server-side: the RPC records the view and is the only
      // writer of view_count, so the counter cannot be inflated by a client.
      const { error } = await supabase.rpc('record_announcement_view', {
        p_announcement_id: announcementId,
      })
      if (error) throw error
      loadData()
    } catch (e) {
      console.error('Failed to mark viewed:', e)
      alert('That could not be marked as read — please try again.')
    }
  }

  const priorityConfig: Record<string, { bg: string; text: string; border: string; icon: any }> = {
    low: { bg: 'bg-[var(--av-surface-elevated)]', text: 'text-[var(--av-text)]', border: 'border-[var(--av-border)]', icon: Info },
    normal: { bg: 'bg-[var(--av-primary-soft)]', text: 'text-[var(--av-primary)]', border: 'border-[var(--av-primary)]/30', icon: Info },
    high: { bg: 'bg-[var(--av-warning-soft)]', text: 'text-[var(--av-warning)]', border: 'border-[var(--av-warning)]/30', icon: AlertTriangle },
    urgent: { bg: 'bg-[var(--av-danger-soft)]', text: 'text-[var(--av-danger)]', border: 'border-[var(--av-danger)]/30', icon: AlertCircle },
  }

  const filteredAnnouncements = isAdmin 
    ? announcements.filter(a => filter === 'all' || a.status === filter)
    : userAnnouncements.filter(a => 
        a.status === 'active' && 
        (filter === 'all' || !a.is_dismissed)
      )

  return (
    <div className="max-w-4xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-accent)] flex items-center justify-center">
            <Megaphone size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-[var(--av-text)]">Announcements</h1>
            <p className="text-sm text-[var(--av-text)]">Company updates and notifications</p>
          </div>
        </div>
        {isAdmin && (
          <button
            onClick={() => { setEditing(null); setShowModal(true) }}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, var(--av-primary))] text-white text-sm"
          >
            <Plus size={16} />
            New Announcement
          </button>
        )}
      </div>

      {/* Filters */}
      <div className="flex gap-2 mb-6">
        {['all', 'active', 'draft'].map(f => (
          <button
            key={f}
            onClick={() => setFilter(f as any)}
            className={`px-4 py-2 rounded-lg text-sm font-medium capitalize ${
              filter === f 
                ? 'bg-[var(--av-primary, var(--av-primary))] text-white' 
                : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
            }`}
          >
            {f}
          </button>
        ))}
      </div>

      {/* Pinned Section */}
      {(isAdmin ? announcements : userAnnouncements).filter(a => a.is_pinned && a.status === 'active').length > 0 && (
        <div className="mb-6">
          <h3 className="text-sm font-medium text-[var(--av-text)] mb-3 flex items-center gap-2">
            <Pin size={14} />
            Pinned
          </h3>
          <div className="space-y-3">
            {(isAdmin ? announcements : userAnnouncements).filter(a => a.is_pinned && a.status === 'active').map(ann => (
              <AnnouncementCard
                key={ann.id}
                announcement={ann}
                isAdmin={isAdmin}
                onEdit={() => { setEditing(ann); setShowModal(true) }}
                onDelete={() => handleDelete(ann.id)}
                onTogglePin={() => handleTogglePin(ann)}
                onDismiss={() => handleDismiss(ann.id)}
                onView={() => handleMarkViewed(ann.id)}
                priorityConfig={priorityConfig}
              />
            ))}
          </div>
        </div>
      )}

      {/* All Announcements */}
      <div className="space-y-3">
        {loading ? (
          <div className="text-center py-12 text-[var(--av-text)]">
            <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
            Loading...
          </div>
        ) : filteredAnnouncements.length === 0 ? (
          <div className="text-center py-12 text-[var(--av-text)] bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
            <Megaphone size={48} className="mx-auto mb-4 text-[var(--av-text-secondary)]" />
            <p className="font-medium mb-2">No announcements</p>
            <p className="text-sm">
              {isAdmin ? 'Create your first announcement' : 'No new announcements'}
            </p>
          </div>
        ) : (
          filteredAnnouncements.map(ann => (
            <AnnouncementCard
              key={ann.id}
              announcement={ann}
              isAdmin={isAdmin}
              onEdit={() => { setEditing(ann); setShowModal(true) }}
              onDelete={() => handleDelete(ann.id)}
              onTogglePin={() => handleTogglePin(ann)}
              onDismiss={() => handleDismiss(ann.id)}
              onView={() => handleMarkViewed(ann.id)}
              priorityConfig={priorityConfig}
            />
          ))
        )}
      </div>

      {/* Create/Edit Modal */}
      {showModal && (
        <AnnouncementModal
          announcement={editing}
          onSave={handleCreate}
          onClose={() => { setShowModal(false); setEditing(null) }}
        />
      )}
    </div>
  )
}

function AnnouncementCard({
  announcement, isAdmin, onEdit, onDelete, onTogglePin, onDismiss, onView, priorityConfig
}: {
  announcement: Announcement | UserAnnouncement
  isAdmin: boolean
  onEdit: () => void
  onDelete: () => void
  onTogglePin: () => void
  onDismiss: () => void
  onView: () => void
  priorityConfig: any
}) {
  const [expanded, setExpanded] = useState(false)
  const priority = priorityConfig[announcement.priority] || priorityConfig.normal
  const PriorityIcon = priority.icon
  const isUserAnn = announcement as any
  const isViewed = 'is_viewed' in announcement ? (announcement as any).is_viewed : false

  return (
    <div 
      className={`bg-[var(--av-surface-elevated)] rounded-xl border ${priority.border} overflow-hidden ${
        !isViewed ? 'ring-2 ring-blue-100' : ''
      }`}
      onClick={() => !isViewed && onView()}
    >
      <div className="p-4">
        <div className="flex items-start gap-3">
          <div className={`w-10 h-10 rounded-lg ${priority.bg} ${priority.text} flex items-center justify-center shrink-0`}>
            <PriorityIcon size={18} />
          </div>
          <div className="flex-1 min-w-0">
            <div className="flex items-center gap-2 mb-1">
              {announcement.is_pinned && <Pin size={14} className="text-[var(--av-warning)] fill-amber-500" />}
              <span className={`px-2 py-0.5 rounded text-xs font-medium uppercase ${priority.bg} ${priority.text}`}>
                {announcement.priority}
              </span>
              <span className="text-xs text-[var(--av-text)]">
                {formatDate(new Date(announcement.created_at))}
              </span>
            </div>
            <h3 className="font-semibold">{announcement.title}</h3>
            <div className="mt-2 text-sm text-[var(--av-text-secondary)] whitespace-pre-wrap">
              {expanded ? announcement.content : announcement.content.slice(0, 200)}
              {announcement.content.length > 200 && !expanded && '...'}
            </div>
            {announcement.content.length > 200 && (
              <button
                onClick={(e) => { e.stopPropagation(); setExpanded(!expanded) }}
                className="text-sm text-[var(--av-primary, var(--av-primary))] mt-2"
              >
                {expanded ? 'Show less' : 'Read more'}
              </button>
            )}
          </div>
        </div>

        <div className="mt-4 flex items-center justify-between">
          <div className="flex items-center gap-2">
            {announcement.author && (
              <div className="flex items-center gap-2 text-sm text-[var(--av-text)]">
                <Avatar name={announcement.author.full_name || 'Staff'} src={announcement.author.avatar_url} size={24} />
                {announcement.author.full_name}
              </div>
            )}
            {isAdmin && (
              <span className="flex items-center gap-1 text-xs text-[var(--av-text)]">
                <Eye size={12} />
                {announcement.view_count || 0} views
              </span>
            )}
          </div>

          <div className="flex items-center gap-2">
            {isUserAnn && announcement.is_dismissible && !isUserAnn.is_dismissed && (
              <button
                onClick={(e) => { e.stopPropagation(); onDismiss() }}
                className="px-3 py-1.5 rounded-lg bg-[var(--av-surface-2)] text-sm hover:bg-[var(--av-surface-2)]"
              >
                Dismiss
              </button>
            )}
            {isAdmin && (
              <>
                <button type="button" aria-label={announcement.is_pinned ? "Unpin announcement" : "Pin announcement"} title={announcement.is_pinned ? "Unpin announcement" : "Pin announcement"} onClick={onTogglePin} className="p-1.5 rounded hover:bg-[var(--av-surface-2)]">
                  <Pin size={16} className={announcement.is_pinned ? 'text-[var(--av-warning)]' : 'text-[var(--av-text)]'} />
                </button>
                <button type="button" aria-label="Edit announcement" title="Edit announcement" onClick={onEdit} className="p-1.5 rounded hover:bg-[var(--av-surface-2)]">
                  <Edit2 size={16} className="text-[var(--av-text)]" />
                </button>
                <button onClick={onDelete} className="p-1.5 rounded hover:bg-[var(--av-danger-soft)]">
                  <Trash2 size={16} className="text-[var(--av-danger)]" />
                </button>
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}

function AnnouncementModal({
  announcement, onSave, onClose
}: {
  announcement?: Announcement | null
  onSave: (d: any) => void
  onClose: () => void
}) {
  const [form, setForm] = useState({
    title: announcement?.title || '',
    content: announcement?.content || '',
    priority: announcement?.priority || 'normal',
    is_pinned: announcement?.is_pinned || false,
    is_dismissible: announcement?.is_dismissible ?? true,
    start_date: announcement?.start_date?.split('T')[0] || new Date().toISOString().split('T')[0],
    end_date: announcement?.end_date?.split('T')[0] || '',
  })

  function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    onSave({
      title: form.title,
      content: form.content,
      priority: form.priority,
      is_pinned: form.is_pinned,
      is_dismissible: form.is_dismissible,
      start_date: form.start_date,
      end_date: form.end_date || null,
    })
  }

  return (
      <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel="Announcement">
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">{announcement ? 'Edit' : 'New'} Announcement</h2>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <X size={18} />
            </button>
          </div>
        <form id="announcement-form" onSubmit={handleSubmit} className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div>
            <label className="block text-sm font-medium mb-2">Title</label>
            <input
              type="text"
              value={form.title}
              onChange={e => setForm({ ...form, title: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              placeholder="Announcement title"
              required
            />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Content</label>
            <textarea
              value={form.content}
              onChange={e => setForm({ ...form, content: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] resize-none"
              rows={6}
              placeholder="Write your announcement..."
              required
            />
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-2">Priority</label>
              <select
                value={form.priority}
                onChange={e => setForm({ ...form, priority: e.target.value as any })}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              >
                <option value="low">Low</option>
                <option value="normal">Normal</option>
                <option value="high">High</option>
                <option value="urgent">Urgent</option>
              </select>
            </div>
            <div>
              <label className="block text-sm font-medium mb-2">Start Date</label>
              <input
                type="date"
                value={form.start_date}
                onChange={e => setForm({ ...form, start_date: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              />
            </div>
          </div>

          <div className="flex flex-wrap gap-4">
            <label className="flex items-center gap-2">
              <input
                type="checkbox"
                checked={form.is_pinned}
                onChange={e => setForm({ ...form, is_pinned: e.target.checked })}
                className="w-4 h-4 rounded"
              />
              <span className="text-sm">Pin to top</span>
            </label>
            <label className="flex items-center gap-2">
              <input
                type="checkbox"
                checked={form.is_dismissible}
                onChange={e => setForm({ ...form, is_dismissible: e.target.checked })}
                className="w-4 h-4 rounded"
              />
              <span className="text-sm">Can be dismissed</span>
            </label>
          </div>

        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose }}
            primary={{ label: 'Publish', type: 'submit', form: 'announcement-form' }}
          />
        </div>
        </div>
      </AvenizeOverlay>
  )
}
