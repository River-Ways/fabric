import { formatDate } from '../lib/format'
// Live Chat Page
// Real-time customer support chat

import { useState, useEffect, useRef, useMemo } from 'react'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId, useActiveStaff, useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import {
  MessageSquare, Send, Search, Circle, X, Minimize2, Maximize2, CheckCircle2, Check
} from 'lucide-react'

interface ChatConversation {
  id: string
  business_id: string
  client_id?: string
  client_name: string
  client_email?: string
  client_phone?: string
  last_message?: string
  last_message_at?: string
  unread_count: number
  status: 'open' | 'closed' | 'pending'
  assigned_to?: string
  assigned_name?: string
  created_at: string
}

interface ChatMessage {
  id: string
  conversation_id: string
  sender_type: 'client' | 'agent' | 'system'
  sender_id?: string
  sender_name?: string
  message: string
  attachment_url?: string
  read_at?: string
  created_at: string
}

const STATUS_COLORS = {
  open: 'bg-[var(--av-success)]',
  closed: 'bg-[var(--av-text-disabled)]',
  pending: 'bg-[var(--av-warning-soft)]0',
}

export default function LiveChatPage() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const { activeStaff, loading: activeStaffLoading } = useActiveStaff()
  const { loading: businessLoading } = useBusiness()
  const { showToast } = useToast()
  const workspaceKey = businessId && activeStaff?.id && activeStaff.business_id === businessId
    ? `${businessId}:${activeStaff.id}`
    : ''
  const workspaceKeyRef = useRef(workspaceKey)
  workspaceKeyRef.current = workspaceKey

  const [conversations, setConversations] = useState<ChatConversation[]>([])
  const [messages, setMessages] = useState<ChatMessage[]>([])
  const [selectedConversation, setSelectedConversation] = useState<ChatConversation | null>(null)
  const selectedConversationIdRef = useRef<string | null>(null)
  selectedConversationIdRef.current = selectedConversation?.id ?? null
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState<string>('open')
  const [newMessage, setNewMessage] = useState('')
  const [sending, setSending] = useState(false)
  const [isMinimized, setIsMinimized] = useState(false)
  const messagesEndRef = useRef<HTMLDivElement>(null)

  const canManage = activeStaff ? ['owner', 'admin', 'manager'].includes(activeStaff.role || 'staff') : false

  useEffect(() => {
    setSelectedConversation(null)
    setMessages([])
    setNewMessage('')
    setSending(false)
  }, [workspaceKey])

  useEffect(() => {
    if (businessLoading || activeStaffLoading) return
    if (!businessId || !activeStaff || activeStaff.business_id !== businessId) {
      setConversations([])
      setMessages([])
      setSelectedConversation(null)
      setLoading(false)
      return
    }
    void fetchConversations()
  }, [businessId, activeStaff?.id, activeStaff?.business_id, businessLoading, activeStaffLoading, statusFilter])

  useEffect(() => {
    if (selectedConversation && selectedConversation.business_id === businessId && workspaceKey) {
      void fetchMessages(selectedConversation.id)
      void markAsRead(selectedConversation.id)
    } else {
      setMessages([])
    }
  }, [selectedConversation?.id, selectedConversation?.business_id, businessId, workspaceKey])

  useEffect(() => {
    // Scroll to bottom on new messages
    messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  // Realtime events are tenant-filtered and invalidated when the selected
  // business or direct staff identity changes.
  useEffect(() => {
    if (!businessId || !workspaceKey || businessLoading || activeStaffLoading) return
    const subscriptionWorkspace = workspaceKey
    const isCurrent = () => workspaceKeyRef.current === subscriptionWorkspace
    const channel = supabase
      .channel(`live-chat:${businessId}:${activeStaff?.id}`)
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'chat_conversations', filter: `business_id=eq.${businessId}` },
        () => { if (isCurrent()) void fetchConversations() }
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'chat_messages', filter: `business_id=eq.${businessId}` },
        (payload) => {
          if (!isCurrent()) return
          if (payload.eventType === 'DELETE') {
            const deletedId = (payload.old as Partial<ChatMessage>)?.id
            if (deletedId) setMessages(prev => prev.filter(message => message.id !== deletedId))
            return
          }
          const msg = payload.new as ChatMessage
          if (selectedConversation?.business_id !== businessId || msg.conversation_id !== selectedConversation.id) return
          if (payload.eventType === 'UPDATE') {
            setMessages(prev => prev.map(message => message.id === msg.id ? { ...message, ...msg } : message))
          } else {
            setMessages(prev => prev.some(m => m.id === msg.id) ? prev : [...prev, msg])
          }
        }
      )
      .subscribe()
    return () => { void supabase.removeChannel(channel) }
  }, [businessId, activeStaff?.id, workspaceKey, businessLoading, activeStaffLoading, selectedConversation?.id])

  async function fetchConversations() {
    const requestWorkspace = workspaceKeyRef.current
    if (businessLoading || activeStaffLoading || !businessId || !activeStaff || activeStaff.business_id !== businessId) return
    try {
      setLoading(true)
      let query = supabase
        .from('chat_conversations')
        .select(`
          *,
          assigned_staff:assigned_to(full_name)
        `)
        .eq('business_id', businessId)
        .order('last_message_at', { ascending: false })

      if (statusFilter !== 'all') query = query.eq('status', statusFilter)
      const { data, error } = await query
      if (workspaceKeyRef.current !== requestWorkspace) return
      if (error) throw error
      const convosWithNames = (data || []).map(c => ({
        ...c,
        assigned_name: c.assigned_staff?.full_name,
      }))
      setConversations(convosWithNames)
      if (selectedConversation && !convosWithNames.some(c => c.id === selectedConversation.id)) {
        setSelectedConversation(null)
        setMessages([])
      }
    } catch (error) {
      if (workspaceKeyRef.current === requestWorkspace) {
        console.error('Error fetching conversations:', error)
        showToast('Failed to load conversations', 'error')
      }
    } finally {
      if (workspaceKeyRef.current === requestWorkspace) setLoading(false)
    }
  }

  async function fetchMessages(conversationId: string) {
    if (!businessId) return
    const requestWorkspace = workspaceKeyRef.current
    const requestBusiness = businessId
    try {
      const { data, error } = await supabase
        .from('chat_messages')
        .select('*')
        .eq('business_id', requestBusiness)
        .eq('conversation_id', conversationId)
        .order('created_at', { ascending: true })
      if (workspaceKeyRef.current !== requestWorkspace) return
      if (error) throw error
      if (selectedConversationIdRef.current !== conversationId) return
      setMessages(data || [])
    } catch (error) {
      if (workspaceKeyRef.current === requestWorkspace) console.error('Error fetching messages:', error)
    }
  }

  async function markAsRead(conversationId: string) {
    const requestWorkspace = workspaceKeyRef.current
    // The read RPC is actor-scoped; never invoke it with a staff identity from
    // another business or after the agent has moved to a different conversation.
    if (!activeStaff || !businessId || activeStaff.business_id !== businessId ||
        selectedConversationIdRef.current !== conversationId) return
    try {
      const { error } = await supabase.rpc('mark_chat_conversation_read', {
        p_conversation_id: conversationId,
      })
      if (error) throw error
      if (workspaceKeyRef.current !== requestWorkspace ||
          selectedConversationIdRef.current !== conversationId) return
      setConversations(prev =>
        prev.map(c => c.id === conversationId && c.business_id === businessId ? { ...c, unread_count: 0 } : c)
      )
    } catch (error) {
      if (workspaceKeyRef.current !== requestWorkspace ||
          selectedConversationIdRef.current !== conversationId) return
      console.error('Error marking as read:', error)
      showToast('That conversation could not be marked as read — please try again.', 'error')
    }
  }

  async function sendMessage() {
    if (!newMessage.trim() || !selectedConversation || !activeStaff || !businessId) return
    if (selectedConversation.business_id !== businessId || activeStaff.business_id !== businessId) return
    const requestWorkspace = workspaceKeyRef.current
    const conversationId = selectedConversation.id
    const messageData = {
      business_id: businessId,
      conversation_id: conversationId,
      sender_type: 'agent' as const,
      sender_id: activeStaff.id,
      sender_name: activeStaff.full_name,
      message: newMessage.trim(),
    }
    setSending(true)
    try {
      const { error } = await supabase.from('chat_messages').insert(messageData)
      if (error) throw error
      if (workspaceKeyRef.current !== requestWorkspace) return
      if (selectedConversationIdRef.current !== conversationId) return
      void fetchMessages(conversationId)
      void fetchConversations()
      setNewMessage('')
    } catch (error) {
      if (workspaceKeyRef.current !== requestWorkspace) return
      console.error('Error sending message:', error)
      showToast('Failed to send message', 'error')
    } finally {
      if (workspaceKeyRef.current === requestWorkspace) setSending(false)
    }
  }

  async function assignConversation(conversation: ChatConversation) {
    if (!activeStaff || !businessId || !canManage || conversation.business_id !== businessId) return
    const requestWorkspace = workspaceKeyRef.current
    try {
      const { error } = await supabase
        .from('chat_conversations')
        .update({ assigned_to: activeStaff.id, status: 'open' })
        .eq('id', conversation.id)
        .eq('business_id', businessId)
      if (error) throw error
      if (workspaceKeyRef.current !== requestWorkspace) return
      showToast('Conversation assigned', 'success')
      void fetchConversations()
    } catch (error) {
      if (workspaceKeyRef.current !== requestWorkspace) return
      console.error('Error assigning conversation:', error)
      showToast('Failed to assign conversation', 'error')
    }
  }

  async function closeConversation(conversation: ChatConversation) {
    if (!activeStaff || !businessId || !canManage || conversation.business_id !== businessId) return
    const requestWorkspace = workspaceKeyRef.current
    try {
      const { error } = await supabase
        .from('chat_conversations')
        .update({ status: 'closed' })
        .eq('id', conversation.id)
        .eq('business_id', businessId)
      if (error) throw error
      if (workspaceKeyRef.current !== requestWorkspace) return
      showToast('Conversation closed', 'success')
      void fetchConversations()
    } catch (error) {
      if (workspaceKeyRef.current !== requestWorkspace) return
      console.error('Error closing conversation:', error)
      showToast('Failed to close conversation', 'error')
    }
  }

  // Filter conversations
  const filteredConversations = useMemo(() => {
    const scoped = conversations.filter(c => c.business_id === businessId)
    if (!searchQuery) return scoped
    const query = searchQuery.toLowerCase()
    return scoped.filter(c =>
      c.client_name.toLowerCase().includes(query) ||
      c.client_email?.toLowerCase().includes(query) ||
      c.last_message?.toLowerCase().includes(query)
    )
  }, [conversations, searchQuery, businessId])

  // Stats
  const stats = useMemo(() => {
    const scoped = conversations.filter(c => c.business_id === businessId)
    const open = scoped.filter(c => c.status === 'open').length
    const pending = scoped.filter(c => c.status === 'pending').length
    const closed = scoped.filter(c => c.status === 'closed').length
    const totalUnread = scoped.reduce((sum, c) => sum + c.unread_count, 0)
    return { open, pending, closed, totalUnread }
  }, [conversations, businessId])

  function formatTime(dateStr: string): string {
    const date = new Date(dateStr)
    const now = new Date()
    const diff = now.getTime() - date.getTime()
    const minutes = Math.floor(diff / 60000)
    const hours = Math.floor(diff / 3600000)
    const days = Math.floor(diff / 86400000)

    if (minutes < 1) return 'Just now'
    if (minutes < 60) return `${minutes}m ago`
    if (hours < 24) return `${hours}h ago`
    if (days < 7) return `${days}d ago`
    return formatDate(date)
  }

  function formatMessageTime(dateStr: string): string {
    return formatTime(dateStr)
  }

  return (
    <div className="av-full-height av-full-height-shell flex bg-gray-50">
      {/* Conversations List */}
      <div className={`${selectedConversation && isMinimized ? 'hidden' : 'w-80'} bg-[var(--av-surface)] border-r border-[var(--av-border)] flex flex-col`}>
        {/* Header */}
        <div className="p-4 border-b border-[var(--av-border)]">
          <div className="flex items-center justify-between mb-3">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">Live Chat</h2>
            <div className="flex items-center gap-2">
              {stats.totalUnread > 0 && (
                <span className="px-2 py-0.5 bg-[var(--av-primary-soft)] text-[var(--av-primary)] text-xs rounded-full">
                  {stats.totalUnread} unread
                </span>
              )}
            </div>
          </div>

          {/* Stats */}
          <div className="flex gap-4 mb-3 text-sm">
            <div className="flex items-center gap-1">
              <Circle className="w-2 h-2 text-[var(--av-success)] fill-green-500" />
              <span className="text-[var(--av-text-muted)]">{stats.open} open</span>
            </div>
            <div className="flex items-center gap-1">
              <Circle className="w-2 h-2 text-[var(--av-warning)] fill-amber-500" />
              <span className="text-[var(--av-text-muted)]">{stats.pending} pending</span>
            </div>
          </div>

          {/* Search */}
          <div className="relative">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--av-text-disabled)]" />
            <input
              type="text"
              placeholder="Search conversations..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              className="w-full pl-10 pr-4 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>
        </div>

        {/* Filter */}
        <div className="px-4 py-2 border-b border-[var(--av-border)] flex gap-2">
          {['open', 'pending', 'closed', 'all'].map(status => (
            <button
              key={status}
              onClick={() => setStatusFilter(status)}
              className={`px-3 py-1 text-xs rounded-full ${
                statusFilter === status
                  ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'
                  : 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)] hover:bg-[var(--av-surface-3)]'
              }`}
            >
              {status.charAt(0).toUpperCase() + status.slice(1)}
            </button>
          ))}
        </div>

        {/* Conversation List */}
        <div className="flex-1 overflow-y-auto">
          {loading ? (
            <div className="p-4 text-center">
              <div className="animate-spin w-6 h-6 border-2 border-[var(--av-primary)] border-t-transparent rounded-full mx-auto"></div>
            </div>
          ) : filteredConversations.length === 0 ? (
            <div className="p-4 text-center text-[var(--av-text-muted)]">
              <MessageSquare className="w-12 h-12 text-[var(--av-text-disabled)] mx-auto" />
              <p className="mt-2">No conversations found</p>
            </div>
          ) : (
            filteredConversations.map(conversation => (
              <div
                key={conversation.id}
                onClick={() => setSelectedConversation(conversation)}
                className={`p-4 border-b border-[var(--av-border)] cursor-pointer hover:bg-gray-50 ${
                  selectedConversation?.id === conversation.id ? 'bg-[var(--av-primary-soft)]' : ''
                }`}
              >
                <div className="flex items-start gap-3">
                  <div className="relative">
                    <div className="w-10 h-10 rounded-full bg-[var(--av-primary-soft)] flex items-center justify-center text-[var(--av-primary)] font-medium">
                      {conversation.client_name.charAt(0).toUpperCase()}
                    </div>
                    <span className={`absolute bottom-0 right-0 w-3 h-3 rounded-full border-2 border-[var(--av-surface)] ${STATUS_COLORS[conversation.status]}`} />
                  </div>
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center justify-between">
                      <p className={`text-sm font-medium truncate ${
                        conversation.unread_count > 0 ? 'text-[var(--av-text)]' : 'text-[var(--av-text-secondary)]'
                      }`}>
                        {conversation.client_name}
                      </p>
                      <span className="text-xs text-[var(--av-text-muted)]">
                        {conversation.last_message_at ? formatTime(conversation.last_message_at) : ''}
                      </span>
                    </div>
                    <p className="text-xs text-[var(--av-text-muted)] truncate">
                      {conversation.last_message || 'No messages yet'}
                    </p>
                    {conversation.assigned_name && (
                      <p className="text-xs text-[var(--av-text-disabled)] mt-1">
                        Assigned to {conversation.assigned_name}
                      </p>
                    )}
                  </div>
                  {conversation.unread_count > 0 && (
                    <span className="w-5 h-5 bg-[var(--av-primary)] text-white text-xs rounded-full flex items-center justify-center">
                      {conversation.unread_count}
                    </span>
                  )}
                </div>
              </div>
            ))
          )}
        </div>
      </div>

      {/* Chat Panel */}
      {selectedConversation?.business_id === businessId ? (
        <div className={`flex-1 flex flex-col bg-[var(--av-surface)] ${isMinimized ? 'h-16' : ''}`}>
          {/* Chat Header */}
          <div className="px-4 py-3 border-b border-[var(--av-border)] flex items-center justify-between">
            <div className="flex items-center gap-3">
              <button aria-label="Minimize chat"
                onClick={() => setIsMinimized(!isMinimized)}
                className="p-1 hover:bg-[var(--av-surface-2)] rounded lg:hidden"
              >
                <X className="w-5 h-5 text-[var(--av-text-muted)]" />
              </button>
              <div className="w-10 h-10 rounded-full bg-[var(--av-primary-soft)] flex items-center justify-center text-[var(--av-primary)] font-medium">
                {selectedConversation.client_name.charAt(0).toUpperCase()}
              </div>
              <div>
                <p className="text-sm font-medium text-[var(--av-text)]">{selectedConversation.client_name}</p>
                <p className="text-xs text-[var(--av-text-muted)]">
                  {selectedConversation.client_email || selectedConversation.client_phone || 'Unknown'}
                </p>
              </div>
            </div>
            <div className="flex items-center gap-2">
              {selectedConversation.status === 'open' && canManage && (
                <button
                  onClick={() => closeConversation(selectedConversation)}
                  className="px-3 py-1.5 text-sm border border-[var(--av-border)] rounded-lg hover:bg-gray-50"
                >
                  Close
                </button>
              )}
              {(!selectedConversation.assigned_to || selectedConversation.assigned_to !== activeStaff?.id) && canManage && (
                <button
                  onClick={() => assignConversation(selectedConversation)}
                  className="px-3 py-1.5 text-sm bg-[var(--av-primary)] text-white rounded-lg hover:bg-[var(--av-primary-hover)]"
                >
                  Take Chat
                </button>
              )}
              <button
                onClick={() => setIsMinimized(!isMinimized)}
                className="p-1.5 hover:bg-[var(--av-surface-2)] rounded"
              >
                {isMinimized ? <Maximize2 className="w-5 h-5" /> : <Minimize2 className="w-5 h-5" />}
              </button>
            </div>
          </div>

          {/* Messages */}
          {!isMinimized && (
            <>
              <div className="flex-1 overflow-y-auto p-4 space-y-4">
                {messages.map(message => (
                  <div
                    key={message.id}
                    className={`flex ${message.sender_type === 'agent' ? 'justify-end' : 'justify-start'}`}
                  >
                    <div className={`max-w-[70%] ${message.sender_type === 'agent' ? 'order-2' : 'order-1'}`}>
                      <div className={`rounded-2xl px-4 py-2 ${
                        message.sender_type === 'agent'
                          ? 'bg-[var(--av-primary)] text-white rounded-br-md'
                          : message.sender_type === 'system'
                          ? 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)] text-center text-xs italic'
                          : 'bg-[var(--av-surface-2)] text-[var(--av-text)] rounded-bl-md'
                      }`}>
                        {message.sender_type !== 'system' && (
                          <p className="text-xs opacity-75 mb-1">{message.sender_name}</p>
                        )}
                        <p className="text-sm whitespace-pre-wrap">{message.message}</p>
                      </div>
                      <p className={`text-xs text-[var(--av-text-disabled)] mt-1 ${
                        message.sender_type === 'agent' ? 'text-right' : 'text-left'
                      }`}>
                        {formatMessageTime(message.created_at)}
                        {message.sender_type === 'agent' && (
                          <span className="ml-1">
                            {message.read_at ? <CheckCircle2 className="w-3 h-3 inline" /> : <Check className="w-3 h-3 inline" />}
                          </span>
                        )}
                      </p>
                    </div>
                  </div>
                ))}
                <div ref={messagesEndRef} />
              </div>

              {/* Input */}
              {selectedConversation.status !== 'closed' && (
                <div className="p-4 border-t border-[var(--av-border)]">
                  <div className="flex items-end gap-3">
                    <div className="flex-1 relative">
                      <textarea
                        value={newMessage}
                        onChange={(e) => setNewMessage(e.target.value)}
                        onKeyDown={(e) => {
                          if (e.key === 'Enter' && !e.shiftKey) {
                            e.preventDefault()
                            sendMessage()
                          }
                        }}
                        placeholder="Type your message..."
                        rows={1}
                        className="w-full px-4 py-3 border border-[var(--av-border)] rounded-2xl resize-none focus:outline-none focus:ring-2 focus:ring-blue-500"
                      />
                    </div>
                    <button aria-label="Send message"
                      onClick={sendMessage}
                      disabled={sending || !newMessage.trim()}
                      className="p-3 bg-[var(--av-primary)] text-white rounded-full hover:bg-[var(--av-primary-hover)] disabled:opacity-50 disabled:cursor-not-allowed"
                    >
                      <Send className="w-5 h-5" />
                    </button>
                  </div>
                  <p className="text-xs text-[var(--av-text-muted)] mt-2">
                    Press Enter to send, Shift+Enter for new line
                  </p>
                </div>
              )}

              {selectedConversation.status === 'closed' && (
                <div className="p-4 bg-gray-50 text-center">
                  <p className="text-sm text-[var(--av-text-muted)]">This conversation has been closed</p>
                </div>
              )}
            </>
          )}
        </div>
      ) : (
        <div className="flex-1 flex items-center justify-center bg-gray-50">
          <div className="text-center">
            <MessageSquare className="w-16 h-16 text-[var(--av-text-disabled)] mx-auto" />
            <p className="mt-4 text-[var(--av-text-muted)]">Select a conversation to start chatting</p>
          </div>
        </div>
      )}
    </div>
  )
}
