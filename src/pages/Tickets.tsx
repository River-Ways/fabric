import { formatDate, formatDateTime } from '../lib/format'
import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import EntitlementGate from '../components/EntitlementGate'
import {
  Ticket, Plus, Search, Clock, AlertTriangle, CheckCircle2,
  ArrowLeft, Send, Lock, Inbox,
  RefreshCw, X, Settings, ArrowUpRight
} from 'lucide-react'

type TicketType = {
  id: string
  subject: string
  description: string | null
  status: 'open' | 'in_progress' | 'waiting' | 'resolved' | 'closed'
  priority: 'low' | 'medium' | 'high' | 'urgent'
  category: string | null
  source: string
  customer_name: string | null
  customer_email: string | null
  assignee_id: string | null
  assignee_name?: string
  first_response_at: string | null
  first_response_due_at: string | null
  resolution_due_at: string | null
  escalation_due_at: string | null
  escalation_to: string | null
  escalated_at: string | null
  sla_policy_id: string | null
  resolved_at: string | null
  resolved_by: string | null
  created_at: string
  updated_at: string
}

type Reply = {
  id: string
  ticket_id: string
  sender_type: 'staff' | 'customer'
  sender_name: string
  content: string
  is_internal: boolean
  created_at: string
}

type StaffMember = {
  id: string
  full_name: string | null
  name: string
}

type SlaPolicy = {
  id: string
  business_id: string
  name: string
  issue_type: string | null
  priority: string | null
  response_time_hours: number | null
  resolution_time_hours: number | null
  escalation_hours: number | null
  escalation_to: string | null
  is_active: boolean | null
}

const STATUS_CONFIG = {
  open: { label: 'Open', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]', icon: Inbox },
  in_progress: { label: 'In Progress', color: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]', icon: RefreshCw },
  waiting: { label: 'Waiting', color: 'bg-orange-100 text-orange-700', icon: Clock },
  resolved: { label: 'Resolved', color: 'bg-[var(--av-success-soft)] text-[var(--av-success)]', icon: CheckCircle2 },
  closed: { label: 'Closed', color: 'bg-[var(--av-surface)] text-[var(--av-text)]', icon: CheckCircle2 },
}

const PRIORITY_CONFIG = {
  low: { label: 'Low', color: 'text-[var(--av-text)]' },
  medium: { label: 'Medium', color: 'text-[var(--av-primary)]' },
  high: { label: 'High', color: 'text-orange-500' },
  urgent: { label: 'Urgent', color: 'text-[var(--av-danger)]' },
}


function ticketSlaState(ticket: TicketType, now = Date.now()): { label: string; tone: string } {
  if (!ticket.sla_policy_id) return { label: 'No SLA configured', tone: 'var(--av-text-muted)' }
  const responseDue = ticket.first_response_due_at ? new Date(ticket.first_response_due_at).getTime() : null
  const responseAt = ticket.first_response_at ? new Date(ticket.first_response_at).getTime() : null
  if (responseDue && responseAt && responseAt > responseDue) return { label: 'Response breached', tone: 'var(--av-danger)' }
  if (responseDue && !responseAt && now > responseDue) return { label: 'Response overdue', tone: 'var(--av-danger)' }
  const resolved = ['resolved', 'closed'].includes(ticket.status)
  const resolutionDue = ticket.resolution_due_at ? new Date(ticket.resolution_due_at).getTime() : null
  const resolvedAt = ticket.resolved_at ? new Date(ticket.resolved_at).getTime() : null
  if (resolutionDue && resolvedAt && resolvedAt > resolutionDue) return { label: 'Resolution breached', tone: 'var(--av-danger)' }
  if (resolutionDue && !resolved && now > resolutionDue) return { label: 'Resolution overdue', tone: 'var(--av-danger)' }
  if (responseDue || resolutionDue) return { label: 'Within target', tone: 'var(--av-success)' }
  return { label: 'SLA has no timed target', tone: 'var(--av-text-muted)' }
}

export default function Tickets() {
  const { staff, session } = useAuth()
  const businessId = staff?.business_id
  const { showToast } = useToast()
  const [tickets, setTickets] = useState<TicketType[]>([])
  const [teamMembers,setTeamMembers] = useState<StaffMember[]>([])
  const [slaPolicies, setSlaPolicies] = useState<SlaPolicy[]>([])
  const [showSlaSettings, setShowSlaSettings] = useState(false)
  const [selectedTicket, setSelectedTicket] = useState<TicketType | null>(null)
  const [replies, setReplies] = useState<Reply[]>([])
  const [newReply, setNewReply] = useState('')
  const [isInternal, setIsInternal] = useState(false)
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState<string>('all')
  const [showNewTicket, setShowNewTicket] = useState(false)
  const [newSubject, setNewSubject] = useState('')
  const [newDescription, setNewDescription] = useState('')
  const [newPriority, setNewPriority] = useState<TicketType['priority']>('medium')
  const [newCategory, setNewCategory] = useState('')

  const loadTickets = useCallback(async () => {
    if (!businessId) { setTickets([]); setSlaPolicies([]); setLoading(false); return }
    setLoading(true)
    try {
      const [{ data, error }, { data: staffData }, { data: policies }] = await Promise.all([
        supabase.from('tickets').select('*').eq('business_id', businessId).order('created_at', { ascending: false }),
        supabase.from('staff').select('id, full_name, name').eq('business_id', businessId),
        supabase.from('sla_policies').select('id,business_id,name,issue_type,priority,response_time_hours,resolution_time_hours,escalation_hours,escalation_to,is_active').eq('business_id', businessId).eq('is_active', true),
      ])
      if (error) throw error
      const staffRows = (staffData ?? []) as StaffMember[]
      const staffMap = new Map(staffRows.map(s => [s.id, s.full_name ?? s.name]))
      setTickets(((data ?? []) as TicketType[]).map(t => ({
        ...t,
        assignee_name: t.assignee_id ? staffMap.get(t.assignee_id) : undefined,
      })))
      setTeamMembers(staffRows)
      setSlaPolicies((policies ?? []) as SlaPolicy[])
    } catch (error) {
      console.error('Ticket load failed:', error)
      setTickets([])
      setTeamMembers([])
      setSlaPolicies([])
      showToast('Tickets could not be loaded.', 'error')
    } finally {
      setLoading(false)
    }
  }, [businessId, showToast])
  useEffect(() => {
    void loadTickets()
  }, [loadTickets])

  const loadTicketDetails = async (ticket: TicketType) => {
    const [{ data: latest }, { data: replyRows }] = await Promise.all([
      supabase.from('tickets').select('*').eq('id', ticket.id).eq('business_id', businessId).maybeSingle(),
      supabase.from('ticket_replies').select('*').eq('ticket_id', ticket.id).order('created_at', { ascending: true }),
    ])
    const latestTicket = latest ? {
      ...(ticket as TicketType),
      ...(latest as TicketType),
      assignee_name: teamMembers.find(member => member.id === (latest as TicketType).assignee_id)?.full_name
        ?? teamMembers.find(member => member.id === (latest as TicketType).assignee_id)?.name
        ?? ticket.assignee_name,
    } : ticket
    setSelectedTicket(latestTicket)
    setReplies((replyRows as Reply[]) ?? [])
  }

  const createTicket = async () => {
    if (!newSubject.trim()) {
      showToast('Enter a subject', 'error')
      return
    }
    if (!businessId) { showToast('Your business membership is not ready.', 'error'); return }
    const matchingPolicy = slaPolicies.find(p => p.priority === newPriority && p.issue_type === 'ticket')
      || slaPolicies.find(p => p.priority === newPriority && (!p.issue_type || p.issue_type === newCategory))
    const { error } = await supabase.from('tickets').insert({
      business_id: businessId,
      sla_policy_id: matchingPolicy?.id ?? null,
      subject: newSubject,
      description: newDescription,
      priority: newPriority,
      category: newCategory || null,
      customer_name: staff?.full_name ?? staff?.name ?? 'Staff',
      customer_email: session?.user?.email ?? '',
      assignee_id: staff?.id,
    })
    if (error) {
      showToast('Failed to create ticket', 'error')
    } else {
      showToast(matchingPolicy ? 'Ticket created with its configured SLA.' : 'Ticket created. No matching SLA policy is configured.', 'success')
      setShowNewTicket(false)
      setNewSubject('')
      setNewDescription('')
      setNewPriority('medium')
      setNewCategory('')
      loadTickets()
    }
  }

  const sendReply = async () => {
    if (!newReply.trim() || !selectedTicket) return
    if (!staff?.id) { showToast('Your staff identity is unavailable.', 'error'); return }
    const { error } = await supabase.from('ticket_replies').insert({
      ticket_id: selectedTicket.id,
      sender_type: 'staff',
      sender_id: staff.id,
      sender_name: staff.full_name ?? staff.name ?? 'Staff',
      content: newReply,
      is_internal: isInternal,
    })
    if (error) {
      showToast('Failed to send reply', 'error')
      return
    }
    setNewReply('')
    setIsInternal(false)
    let nextTicket = selectedTicket
    if (selectedTicket.status === 'open' || selectedTicket.status === 'waiting') {
      const { error: statusErr } = await supabase.from('tickets')
        .update({ status: 'in_progress' })
        .eq('id', selectedTicket.id)
        .eq('business_id', businessId)
      if (statusErr) {
        showToast('Reply saved, but ticket status could not be updated.', 'error')
      } else {
        nextTicket = { ...selectedTicket, status: 'in_progress' }
      }
    }
    await loadTicketDetails(nextTicket)
    void loadTickets()
  }

  const updateStatus = async (ticketId: string, status: TicketType['status']) => {
    const { error } = await supabase.from('tickets').update({ status }).eq('id', ticketId).eq('business_id', businessId)
    if (error) {
      showToast('Failed to update status', 'error')
      return
    }
    showToast(`Status updated to ${STATUS_CONFIG[status].label}`, 'success')
    if (selectedTicket?.id === ticketId) {
      await loadTicketDetails({ ...selectedTicket, status })
    }
    loadTickets()
  }

  


  const escalateTicket = async (ticket: TicketType) => {
    if (!businessId || !ticket.escalation_to || !ticket.escalation_due_at) return
    if (ticket.escalated_at) { showToast('This ticket has already been escalated.', 'error'); return }
    if (Date.now() < new Date(ticket.escalation_due_at).getTime()) { showToast('The configured escalation threshold has not been reached.', 'error'); return }
    const now = new Date().toISOString()
    const { data, error } = await supabase.from('tickets').update({
      assignee_id: ticket.escalation_to,
      escalated_at: now,
    }).eq('id', ticket.id).eq('business_id', businessId).is('escalated_at', null).select('id').maybeSingle()
    if (error || !data) { showToast('Escalation failed. Check ticket state and your role.', 'error'); return }
    const target = teamMembers.find(member => member.id === ticket.escalation_to)
    setSelectedTicket({ ...ticket, assignee_id: ticket.escalation_to, assignee_name: target?.full_name ?? target?.name ?? 'Escalation owner', escalated_at: now })
    showToast('Ticket escalated and recorded in its activity history.', 'success')
    void loadTickets()
  }

  const filteredTickets = tickets.filter((t) => {
    if (statusFilter !== 'all' && t.status !== statusFilter) return false
    if (searchQuery && !t.subject.toLowerCase().includes(searchQuery.toLowerCase())) return false
    return true
  })

  const stats = {
    open: tickets.filter((t) => t.status === 'open').length,
    inProgress: tickets.filter((t) => t.status === 'in_progress').length,
    resolved: tickets.filter((t) => t.status === 'resolved' || t.status === 'closed').length,
    urgent: tickets.filter((t) => t.priority === 'urgent' && !['resolved', 'closed'].includes(t.status)).length,
  }

  return (
    <EntitlementGate feature="support_tickets" modal={true}>
    <div className="av-full-height av-full-height-app flex">
      {/* Ticket List */}
      <div className={`${selectedTicket ? 'hidden md:flex' : 'flex'} w-full md:w-80 bg-[var(--av-surface)] border-r border-[var(--av-border-strong)]/[0.06] flex-col`}>
        {/* Header */}
        <div className="p-4 border-b border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center justify-between mb-3">
            <h2 className="text-sm font-semibold text-[var(--av-text)]">Tickets</h2>
            <div className="flex items-center gap-2">
              {['owner','admin'].includes(staff?.role || '') && <button onClick={() => setShowSlaSettings(true)} className="p-2 rounded-lg border border-[var(--av-border)]" title="Configure SLA targets"><Settings size={16} /></button>}
              <button onClick={() => setShowNewTicket(true)} className="p-2 rounded-lg avenize-gradient text-white" title="Create ticket"><Plus size={16} /></button>
            </div>
          </div>
          <div className="relative mb-3">
            <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
            <input
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search tickets..."
              className="w-full pl-8 pr-3 py-2 text-sm rounded-lg border border-[var(--av-border)]"
            />
          </div>
          {/* Status Filters */}
          <div className="flex gap-1 flex-wrap">
            {[
              { id: 'all', label: 'All', count: tickets.length },
              { id: 'open', label: 'Open', count: stats.open },
              { id: 'in_progress', label: 'Active', count: stats.inProgress },
              { id: 'resolved', label: 'Done', count: stats.resolved },
            ].map((f) => (
              <button
                key={f.id}
                onClick={() => setStatusFilter(f.id)}
                className={`px-2 py-1 rounded text-xs font-medium transition ${
                  statusFilter === f.id
                    ? 'avenize-gradient text-white'
                    : 'bg-black/[0.04] text-[var(--av-text)]/60'
                }`}
              >
                {f.label} {f.count}
              </button>
            ))}
          </div>
        </div>

        {/* Ticket List */}
        <div className="flex-1 overflow-y-auto">
          {loading ? (
            <div className="p-4 space-y-3">
              {[1, 2, 3].map((i) => (
                <div key={i} className="h-20 bg-[var(--av-surface-3)] rounded-xl animate-pulse" />
              ))}
            </div>
          ) : filteredTickets.length === 0 ? (
            <div className="p-8 text-center text-[var(--av-text)]">
              <Ticket size={32} className="mx-auto mb-2 opacity-30" />
              <p className="text-sm">No tickets found</p>
            </div>
          ) : (
            filteredTickets.map((ticket) => {
              const sla = ticketSlaState(ticket)
              return (
                <button
                  key={ticket.id}
                  onClick={() => loadTicketDetails(ticket)}
                  className={`w-full p-4 text-left border-b border-[var(--av-border-strong)]/[0.04] transition ${
                    selectedTicket?.id === ticket.id
                      ? 'bg-[var(--av-primary-subtle)]'
                      : 'hover:bg-[var(--av-surface-3)]'
                  }`}
                >
                  <div className="flex items-start justify-between gap-2 mb-1">
                    <span className={`text-xs px-2 py-0.5 rounded-full ${STATUS_CONFIG[ticket.status].color}`}>
                      {STATUS_CONFIG[ticket.status].label}
                    </span>
                    {ticket.priority === 'urgent' && (
                      <AlertTriangle size={14} className="text-[var(--av-danger)]" />
                    )}
                  </div>
                  <p className="text-sm font-medium text-[var(--av-text)] line-clamp-1">{ticket.subject}</p>
                  <p className="text-xs text-[var(--av-text)] mt-1">
                    {ticket.customer_name ?? 'Unknown'} · {formatDate(new Date(ticket.created_at))}
                  </p>
                  <p className="text-xs mt-1" style={{ color: sla.tone }}>{sla.label}</p>
                </button>
              )
            })
          )}
        </div>
      </div>

      {/* Ticket Detail */}
      {selectedTicket ? (
        <div className="flex-1 flex flex-col min-w-0 bg-[#F8F9FA]">
          {/* Header */}
          <div className="px-4 py-3 bg-[var(--av-surface)] border-b border-[var(--av-border-strong)]/[0.06] flex items-center gap-3">
            <button
              onClick={() => setSelectedTicket(null)}
              className="md:hidden p-2 hover:bg-black/[0.05] rounded-lg"
            >
              <ArrowLeft size={20} />
            </button>
            <div className="flex-1 min-w-0">
              <h2 className="font-medium text-[var(--av-text)] truncate">{selectedTicket.subject}</h2>
              <p className="text-xs text-[var(--av-text)]">
                #{selectedTicket.id.slice(0, 8)} · {selectedTicket.customer_name ?? 'Unknown customer'} · {ticketSlaState(selectedTicket).label}
              </p>
              {(selectedTicket.first_response_due_at || selectedTicket.resolution_due_at) && <p className="text-[11px] text-[var(--av-text-muted)] mt-1">{selectedTicket.first_response_due_at ? 'Response by ' + formatDateTime(new Date(selectedTicket.first_response_due_at)) : 'No response target'} · {selectedTicket.resolution_due_at ? 'Resolve by ' + formatDateTime(new Date(selectedTicket.resolution_due_at)) : 'No resolution target'}{selectedTicket.escalation_due_at ? ' · Escalation due ' + formatDateTime(new Date(selectedTicket.escalation_due_at)) : ''}{selectedTicket.escalated_at ? ' · Escalated ' + formatDateTime(new Date(selectedTicket.escalated_at)) : ''}</p>}
              {selectedTicket.resolved_at && <p className="text-[11px] text-[var(--av-text-muted)] mt-1">
                Resolved {formatDateTime(new Date(selectedTicket.resolved_at))}
                {selectedTicket.resolved_by ? ` · By ${teamMembers.find(member => member.id === selectedTicket.resolved_by)?.full_name || teamMembers.find(member => member.id === selectedTicket.resolved_by)?.name || 'Business team'}` : ''}
              </p>}
            </div>
            <div className="flex items-center gap-2">
              {!['resolved','closed'].includes(selectedTicket.status) && selectedTicket.escalation_due_at && selectedTicket.escalation_to && !selectedTicket.escalated_at && Date.now() >= new Date(selectedTicket.escalation_due_at).getTime() && ['owner','admin','manager'].includes(staff?.role || '') && <button onClick={() => void escalateTicket(selectedTicket)} className="text-xs flex items-center gap-1 px-2 py-1.5 rounded-lg border border-[var(--av-warning)] text-[var(--av-warning)]"><ArrowUpRight size={13} /> Escalate</button>}
              <select
                value={selectedTicket.status}
                onChange={(e) => updateStatus(selectedTicket.id, e.target.value as TicketType['status'])}
                className="text-xs rounded-lg border border-[var(--av-border)] px-2 py-1.5"
              >
                {Object.entries(STATUS_CONFIG).map(([key, val]) => (
                  <option key={key} value={key}>{val.label}</option>
                ))}
              </select>
            </div>
          </div>

          {/* Replies */}
          <div className="flex-1 overflow-y-auto p-4 space-y-4">
            {/* Original Ticket */}
            <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-4 border border-[var(--av-border-strong)]/[0.06]">
              <div className="flex items-center gap-2 mb-2">
                <div className="w-8 h-8 rounded-full bg-[var(--av-surface-3)] flex items-center justify-center text-sm font-medium">
                  {selectedTicket.customer_name?.charAt(0) ?? '?'}
                </div>
                <div>
                  <p className="text-sm font-medium">{selectedTicket.customer_name ?? 'Customer'}</p>
                  <p className="text-xs text-[var(--av-text)]">{formatDateTime(new Date(selectedTicket.created_at))}</p>
                </div>
                <div className="ml-auto flex items-center gap-2">
                  <span className={`text-xs px-2 py-0.5 rounded-full ${PRIORITY_CONFIG[selectedTicket.priority].color} bg-current/10`}>
                    {PRIORITY_CONFIG[selectedTicket.priority].label}
                  </span>
                </div>
              </div>
              <p className="text-sm text-[var(--av-text)] whitespace-pre-wrap">{selectedTicket.description}</p>
            </div>

            {/* Replies */}
            {replies.map((reply) => (
              <div
                key={reply.id}
                className={`rounded-2xl p-4 border ${
                  reply.is_internal
                    ? 'bg-[var(--av-warning-soft)] border-[var(--av-warning-soft)]'
                    : 'bg-[var(--av-surface)] border-[var(--av-border-strong)]/[0.06]'
                }`}
              >
                <div className="flex items-center gap-2 mb-2">
                  <div className={`w-8 h-8 rounded-full flex items-center justify-center text-sm font-medium ${
                    reply.sender_type === 'staff' ? 'avenize-gradient text-white' : 'bg-[var(--av-surface-3)]'
                  }`}>
                    {reply.sender_name?.charAt(0) ?? '?'}
                  </div>
                  <div className="flex-1">
                    <p className="text-sm font-medium">
                      {reply.sender_name}
                      {reply.is_internal && (
                        <span className="ml-2 text-xs bg-[var(--av-warning-soft)] text-[var(--av-warning)] px-1.5 py-0.5 rounded">Internal</span>
                      )}
                    </p>
                    <p className="text-xs text-[var(--av-text)]">{formatDateTime(new Date(reply.created_at))}</p>
                  </div>
                </div>
                <p className="text-sm text-[var(--av-text)] whitespace-pre-wrap">{reply.content}</p>
              </div>
            ))}
          </div>

          {/* Reply Composer */}
          <div className="p-4 bg-[var(--av-surface)] border-t border-[var(--av-border-strong)]/[0.06]">
            <div className="flex items-center gap-2 mb-2">
              <textarea
                value={newReply}
                onChange={(e) => setNewReply(e.target.value)}
                placeholder="Type your reply..."
                className="flex-1 resize-none rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
                rows={2}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && e.ctrlKey) sendReply()
                }}
              />
            </div>
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-3">
                <label className="flex items-center gap-1.5 text-xs text-[var(--av-text)] cursor-pointer">
                  <input
                    type="checkbox"
                    checked={isInternal}
                    onChange={(e) => setIsInternal(e.target.checked)}
                    className="rounded"
                  />
                  <Lock size={12} />
                  Internal note
                </label>
              </div>
              <button
                onClick={sendReply}
                disabled={!newReply.trim()}
                className="flex items-center gap-2 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium disabled:opacity-50"
              >
                <Send size={14} />
                Send
              </button>
            </div>
          </div>
        </div>
      ) : (
        /* Empty State */
        <div className="hidden md:flex flex-1 items-center justify-center bg-[#F8F9FA]">
          <div className="text-center">
            <Ticket size={64} className="mx-auto mb-4 text-[var(--av-text)]/40" />
            <h2 className="text-lg font-medium text-[var(--av-text)]">Select a ticket</h2>
            <p className="text-sm text-[var(--av-text)] mt-1">Choose a ticket from the list to view details</p>
          </div>
        </div>
      )}

      {showSlaSettings && businessId && <SlaPolicyModal businessId={businessId} policies={slaPolicies} staffMembers={teamMembers} onClose={() => setShowSlaSettings(false)} onSaved={() => { setShowSlaSettings(false); void loadTickets() }} />}
      {/* New Ticket Modal */}
      {showNewTicket && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg shadow-xl">
            <div className="px-6 py-4 border-b border-[var(--av-border-strong)]/[0.06] flex items-center justify-between">
              <h2 className="text-lg font-semibold">New Ticket</h2>
              <button onClick={() => setShowNewTicket(false)} className="p-2 hover:bg-black/[0.05] rounded-lg">
                <X size={20} />
              </button>
            </div>
            <div className="p-6 space-y-4">
              <div>
                <label className="text-sm font-medium block mb-1">Subject</label>
                <input
                  value={newSubject}
                  onChange={(e) => setNewSubject(e.target.value)}
                  placeholder="Brief description of the issue"
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
                />
              </div>
              <div>
                <label className="text-sm font-medium block mb-1">Description</label>
                <textarea
                  value={newDescription}
                  onChange={(e) => setNewDescription(e.target.value)}
                  placeholder="Detailed description..."
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
                  rows={4}
                />
              </div>
              <div className="flex gap-4">
                <div className="flex-1">
                  <label className="text-sm font-medium block mb-1">Priority</label>
                  <select
                    value={newPriority}
                    onChange={(e) => setNewPriority(e.target.value as TicketType['priority'])}
                    className="w-full px-3 py-2 rounded-lg border border-[var(--av-border)]"
                  >
                    <option value="low">Low</option>
                    <option value="medium">Medium</option>
                    <option value="high">High</option>
                    <option value="urgent">Urgent</option>
                  </select>
                </div>
                <div className="flex-1">
                  <label className="text-sm font-medium block mb-1">Category</label>
                  <select
                    value={newCategory}
                    onChange={(e) => setNewCategory(e.target.value)}
                    className="w-full px-3 py-2 rounded-lg border border-[var(--av-border)]"
                  >
                    <option value="">Select...</option>
                    <option value="bug">Bug</option>
                    <option value="feature">Feature Request</option>
                    <option value="billing">Billing</option>
                    <option value="support">Support</option>
                    <option value="other">Other</option>
                  </select>
                </div>
              </div>
            </div>
            <div className="px-6 py-4 border-t border-[var(--av-border-strong)]/[0.06] flex justify-end gap-3">
              <button
                onClick={() => setShowNewTicket(false)}
                className="px-4 py-2 rounded-lg border border-[var(--av-border)] text-sm hover:bg-[var(--av-surface-3)]"
              >
                Cancel
              </button>
              <button
                onClick={createTicket}
                className="flex items-center gap-2 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium"
              >
                <Plus size={16} />
                Create Ticket
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
    </EntitlementGate>
  )
}


function SlaPolicyModal({ businessId, policies, staffMembers, onClose, onSaved }: { businessId: string; policies: SlaPolicy[]; staffMembers: StaffMember[]; onClose: () => void; onSaved: () => void }) {
  const { showToast } = useToast()
  const [priority, setPriority] = useState('medium')
  const [responseHours, setResponseHours] = useState('')
  const [resolutionHours, setResolutionHours] = useState('')
  const [escalationHours, setEscalationHours] = useState('')
  const [escalationTo, setEscalationTo] = useState('')
  const [saving, setSaving] = useState(false)
  const existing = policies.find(p => p.issue_type === 'ticket' && p.priority === priority)

  useEffect(() => {
    setResponseHours(existing?.response_time_hours == null ? '' : String(existing.response_time_hours))
    setResolutionHours(existing?.resolution_time_hours == null ? '' : String(existing.resolution_time_hours))
    setEscalationHours(existing?.escalation_hours == null ? '' : String(existing.escalation_hours))
    setEscalationTo(existing?.escalation_to || '')
  }, [priority, existing?.id, existing?.response_time_hours, existing?.resolution_time_hours, existing?.escalation_hours, existing?.escalation_to])

  const save = async () => {
    const response = Number(responseHours)
    const resolution = Number(resolutionHours)
    const escalation = escalationHours.trim() === '' ? null : Number(escalationHours)
    if (!Number.isInteger(response) || response < 1 || !Number.isInteger(resolution) || resolution < response) {
      showToast('Enter a positive response target and a resolution target no shorter than response.', 'error')
      return
    }
    if (escalation !== null && (!Number.isInteger(escalation) || escalation < 1 || !escalationTo)) {
      showToast('Choose an escalation owner and a positive escalation threshold.', 'error')
      return
    }
    setSaving(true)
    const payload = {
      business_id: businessId,
      name: 'Ticket ' + priority + ' SLA',
      issue_type: 'ticket',
      priority,
      response_time_hours: response,
      resolution_time_hours: resolution,
      escalation_hours: escalation,
      escalation_to: escalation === null ? null : escalationTo,
      is_active: true,
    }
    const result = existing
      ? await supabase.from('sla_policies').update(payload).eq('id', existing.id).eq('business_id', businessId).select('id').maybeSingle()
      : await supabase.from('sla_policies').insert(payload).select('id').maybeSingle()
    setSaving(false)
    if (result.error || !result.data) { showToast('Could not save SLA policy. Confirm owner/admin access.', 'error'); return }
    showToast('Ticket SLA policy saved.', 'success')
    onSaved()
  }

  return <div className="fixed inset-0 z-50 bg-black/40 flex items-end md:items-center justify-center p-0 md:p-6"><div className="bg-[var(--av-surface-elevated)] w-full md:max-w-lg md:rounded-2xl rounded-t-2xl max-h-[90vh] overflow-auto shadow-xl">
    <div className="p-5 border-b border-[var(--av-border)] flex items-center justify-between"><h2 className="font-semibold">Ticket SLA policies</h2><button onClick={onClose} className="p-2 rounded-lg hover:bg-black/[0.05]"><X size={18} /></button></div>
    <div className="p-5 space-y-4">
      <p className="text-xs text-[var(--av-text-muted)]">Set internal targets for each priority. Times use calendar hours, not business hours. Escalation is manual when due; it is not an automatic customer promise. No target is applied until your business configures it.</p>
      <label className="block text-sm">Priority<select className="mt-1 w-full px-3 py-2 rounded-lg border border-[var(--av-border)] bg-white" value={priority} onChange={e => setPriority(e.target.value)}>{['low','medium','high','urgent'].map(x => <option key={x} value={x}>{x}</option>)}</select></label>
      <div className="grid grid-cols-2 gap-3">
        <label className="block text-sm">First response (hours)<input className="mt-1 w-full px-3 py-2 rounded-lg border border-[var(--av-border)]" type="number" min="1" step="1" value={responseHours} onChange={e => setResponseHours(e.target.value)} placeholder="e.g. 8" /></label>
        <label className="block text-sm">Resolution (hours)<input className="mt-1 w-full px-3 py-2 rounded-lg border border-[var(--av-border)]" type="number" min="1" step="1" value={resolutionHours} onChange={e => setResolutionHours(e.target.value)} placeholder="e.g. 48" /></label>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <label className="block text-sm">Escalate after (hours)<input className="mt-1 w-full px-3 py-2 rounded-lg border border-[var(--av-border)]" type="number" min="1" step="1" value={escalationHours} onChange={e => setEscalationHours(e.target.value)} placeholder="Optional" /></label>
        <label className="block text-sm">Escalation owner<select className="mt-1 w-full px-3 py-2 rounded-lg border border-[var(--av-border)] bg-white" value={escalationTo} onChange={e => setEscalationTo(e.target.value)}><option value="">Select owner</option>{staffMembers.map(s => <option key={s.id} value={s.id}>{s.full_name ?? s.name}</option>)}</select></label>
      </div>
      {existing && <p className="text-xs text-[var(--av-text-muted)]">An active policy exists for this priority. Saving updates it for future tickets; existing ticket due dates remain unchanged.</p>}
    </div>
    <div className="p-5 border-t border-[var(--av-border)] flex justify-end gap-2"><button onClick={onClose} className="px-4 py-2 rounded-lg border border-[var(--av-border)] text-sm">Cancel</button><button onClick={() => void save()} disabled={saving} className="px-4 py-2 rounded-lg avenize-gradient text-white text-sm disabled:opacity-50">{saving ? 'Saving…' : 'Save policy'}</button></div>
  </div></div>
}
