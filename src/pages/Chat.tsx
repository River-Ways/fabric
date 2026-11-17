import { formatTime as formatTimeLib, formatDate as formatDateLib } from '../lib/format'
import { useEffect, useState, useRef, useCallback } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId, useActiveStaff, useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import FeatureSuggestions from '../components/FeatureSuggestions'
import { Avatar } from '../components/ImageComponents'
import { Send, Hash, Plus, ArrowLeft, Smile, Trash2, Paperclip, Users, FileText, ExternalLink, X, ListTodo } from 'lucide-react'

type Channel = {
  id: string
  name: string
  description: string | null
  type: 'public' | 'private' | 'direct'
  unread_count: number
  last_message_at: string | null
}

type Message = {
  id: string
  channel_id: string
  sender_id: string | null
  sender_name?: string
  content: string
  message_type: 'text' | 'system' | 'file'
  parent_id: string | null
  created_at: string
  reactions?: Reaction[]
  shared_document_id?: string | null
  shared_document_access?: string | null
  shared_document_expires_at?: string | null
}

type Reaction = {
  emoji: string
  count: number
  reacted: boolean
}

type StaffMember = {
  id: string
  full_name: string | null
  name: string
  email?: string | null
  avatar_url?: string | null
}

type SharedDocument = { id: string; title: string; file_url: string | null; document_type: string | null }

const EMOJIS = ['👍', '❤️', '😂', '😮', '😢', '🙏']

export default function Chat() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const { activeStaff, loading: activeStaffLoading } = useActiveStaff()
  const { loading: businessLoading } = useBusiness()
  const { showToast } = useToast()
  // Async chat actions must not write stale results into a newly selected workspace.
  const workspaceKey = businessId && activeStaff?.id && activeStaff.business_id === businessId
    ? `${businessId}:${activeStaff.id}`
    : ''
  const workspaceKeyRef = useRef(workspaceKey)
  workspaceKeyRef.current = workspaceKey
  const [channels, setChannels] = useState<Channel[]>([])
  const [selectedChannel, setSelectedChannel] = useState<Channel | null>(null)
  const [messages, setMessages] = useState<Message[]>([])
  const messagesRef = useRef<Message[]>([])
  messagesRef.current = messages
  const [newMessage, setNewMessage] = useState('')
  const [loading, setLoading] = useState(true)
  const [creatingChannel, setCreatingChannel] = useState(false)
  const [newChannelName, setNewChannelName] = useState('')
  const [showDirectPicker, setShowDirectPicker] = useState(false)
  const [showDocumentPicker, setShowDocumentPicker] = useState(false)
  const [teamMembers, setTeamMembers] = useState<StaffMember[]>([])
  const [documents, setDocuments] = useState<SharedDocument[]>([])
  const [showEmojiPicker, setShowEmojiPicker] = useState<string | null>(null)
  const [convertingTaskFor, setConvertingTaskFor] = useState<string | null>(null)
  const messagesEndRef = useRef<HTMLDivElement>(null)
  const channelListRef = useRef<HTMLDivElement>(null)

  const scrollToBottom = useCallback(() => {
    messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [])

  const loadChannels = useCallback(async (isCurrent: () => boolean = () => true) => {
    const requestWorkspace = workspaceKey
    const stillCurrent = () => isCurrent() && workspaceKeyRef.current === requestWorkspace
    if (businessLoading || activeStaffLoading) {
      setLoading(true)
      return
    }
    if (!businessId || !activeStaff?.id || activeStaff.business_id !== businessId) {
      setChannels([])
      setTeamMembers([])
      setDocuments([])
      setSelectedChannel(null)
      setMessages([])
      setLoading(false)
      return
    }

    setLoading(true)
    try {
      // Do not use get_my_channels(): its legacy no-argument contract returns
      // every business membership. The selected business is the UI boundary.
      const [channelResult, teamResult, documentResult] = await Promise.all([
        supabase.from('channels').select('*')
          .eq('business_id', businessId)
          .order('created_at', { ascending: true }),
        supabase.from('staff').select('id,full_name,name,email,avatar_url')
          .eq('business_id', businessId)
          .not('active', 'is', false)
          .not('is_active', 'is', false)
          .order('name'),
        supabase.from('company_documents').select('id,title,file_url,document_type')
          .eq('business_id', businessId)
          .eq('status', 'active')
          .order('title'),
      ])
      if (!stillCurrent()) return
      if (channelResult.error) throw channelResult.error
      if (teamResult.error) throw teamResult.error
      if (documentResult.error) throw documentResult.error
      setChannels((channelResult.data ?? []) as Channel[])
      setTeamMembers((teamResult.data ?? []) as StaffMember[])
      setDocuments((documentResult.data ?? []) as SharedDocument[])
    } catch (err) {
      console.error('Failed to load selected-business chat:', err)
      if (!stillCurrent()) return
      setChannels([])
      setTeamMembers([])
      setDocuments([])
    } finally {
      if (stillCurrent()) setLoading(false)
    }
  }, [businessId, activeStaff?.id, activeStaff?.business_id, businessLoading, activeStaffLoading, workspaceKey])

  const loadMessages = useCallback(async (channelId: string, isCurrent: () => boolean = () => true) => {
    const requestWorkspace = workspaceKey
    const stillCurrent = () => isCurrent() && workspaceKeyRef.current === requestWorkspace
    if (!businessId) {
      setMessages([])
      return
    }
    setLoading(true)
    try {
      const { data: messagesData, error: messagesError } = await supabase
        .from('messages')
        .select('*')
        .eq('channel_id', channelId)
        .order('created_at', { ascending: true })
        .limit(100)
      if (messagesError) throw messagesError

      // Sender labels are resolved only inside the selected business.
      const { data: staffData, error: staffError } = await supabase.from('staff')
        .select('id, full_name, name')
        .eq('business_id', businessId)
      if (staffError) throw staffError
      const messageIds = (messagesData ?? []).map((message: any) => message.id)
      const { data: reactionData, error: reactionError } = messageIds.length
        ? await supabase.from('message_reactions').select('message_id, staff_id, emoji').in('message_id', messageIds)
        : { data: [], error: null }
      if (reactionError) throw reactionError
      if (!stillCurrent()) return

      const staffMap = new Map((staffData ?? []).map((member: StaffMember) => [member.id, member.full_name ?? member.name]))
      const reactionsByMessage = new Map<string, Map<string, { count: number; reacted: boolean }>>()
      for (const reaction of reactionData ?? []) {
        const byEmoji = reactionsByMessage.get(reaction.message_id) ?? new Map()
        const aggregate = byEmoji.get(reaction.emoji) ?? { count: 0, reacted: false }
        aggregate.count += 1
        aggregate.reacted ||= reaction.staff_id === activeStaff?.id
        byEmoji.set(reaction.emoji, aggregate)
        reactionsByMessage.set(reaction.message_id, byEmoji)
      }
      const enrichedMessages = (messagesData ?? []).map((message: any) => ({
        ...message,
        sender_name: message.sender_id ? staffMap.get(message.sender_id) : 'Avenize',
        reactions: [...(reactionsByMessage.get(message.id) ?? new Map())]
          .map(([emoji, aggregate]) => ({ emoji, ...aggregate })),
      }))
      setMessages(enrichedMessages as Message[])
    } catch (err) {
      console.error('Failed to load messages:', err)
      if (stillCurrent()) setMessages([])
    } finally {
      if (stillCurrent()) {
        setLoading(false)
        setTimeout(scrollToBottom, 100)
      }
    }
  }, [activeStaff?.id, businessId, scrollToBottom, workspaceKey])

  useEffect(() => {
    let current = true
    setChannels([])
    setTeamMembers([])
    setDocuments([])
    setSelectedChannel(null)
    setMessages([])
    void loadChannels(() => current)
    return () => { current = false }
  }, [loadChannels])

  useEffect(() => {
    if (!selectedChannel || !businessId || !activeStaff?.id || activeStaff.business_id !== businessId) return
    let current = true
    const subscriptionWorkspace = workspaceKey
    const subscriptionStaffId = activeStaff.id
    const isSubscriptionCurrent = () => current && workspaceKeyRef.current === subscriptionWorkspace
    void loadMessages(selectedChannel.id, isSubscriptionCurrent)

    // Subscribe only to the selected channel and selected-business sender rows.
    const channel = supabase
      .channel(`chat:${selectedChannel.id}`)
      .on('postgres_changes', {
        event: '*',
        schema: 'public',
        table: 'messages',
        filter: `channel_id=eq.${selectedChannel.id}`,
      }, async (payload) => {
        if (!isSubscriptionCurrent()) return
        if (payload.eventType === 'DELETE') {
          const deletedId = (payload.old as any)?.id
          if (deletedId) setMessages(prev => prev.filter(message => message.id !== deletedId))
          return
        }
        const changed = payload.new as any
        if (payload.eventType === 'UPDATE') {
          setMessages(prev => prev.map(message => message.id === changed.id
            ? { ...message, ...changed }
            : message))
          return
        }
        const { data: senderData } = await supabase
          .from('staff')
          .select('full_name, name')
          .eq('business_id', businessId)
          .eq('id', changed.sender_id)
          .maybeSingle()
        if (!isSubscriptionCurrent()) return
        setMessages((prev) => prev.some(message => message.id === changed.id)
          ? prev
          : [...prev, {
            ...changed,
            sender_name: senderData?.full_name ?? senderData?.name ?? 'Unknown',
            reactions: [],
          } as Message])
        setTimeout(scrollToBottom, 100)
      })
      .on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'message_reactions',
      }, async (payload) => {
        if (!isSubscriptionCurrent()) return
        const reaction = payload.new as any
        if (!messagesRef.current.some(message => message.id === reaction.message_id)) return
        const { data, error } = await supabase.from('message_reactions')
          .select('staff_id, emoji')
          .eq('message_id', reaction.message_id)
        if (error || !isSubscriptionCurrent()) return
        const grouped = new Map<string, { count: number; reacted: boolean }>()
        for (const item of data ?? []) {
          const aggregate = grouped.get(item.emoji) ?? { count: 0, reacted: false }
          aggregate.count += 1
          aggregate.reacted ||= item.staff_id === subscriptionStaffId
          grouped.set(item.emoji, aggregate)
        }
        setMessages(prev => prev.map(message => message.id === reaction.message_id
          ? { ...message, reactions: [...grouped].map(([emoji, aggregate]) => ({ emoji, ...aggregate })) }
          : message))
      })
      .subscribe()

    return () => {
      current = false
      supabase.removeChannel(channel)
    }
  }, [selectedChannel?.id, businessId, activeStaff?.id, activeStaff?.business_id, loadMessages, scrollToBottom, workspaceKey])

  const startDirectMessage = async (memberId: string) => {
    if (!businessId || !activeStaff?.id || activeStaff.business_id !== businessId || memberId === activeStaff.id) return
    const actionWorkspace = workspaceKeyRef.current
    const { data, error } = await supabase.rpc('create_direct_channel', { p_business_id: businessId, p_other_staff_id: memberId })
    if (error || !data) { if (workspaceKeyRef.current === actionWorkspace) showToast(error?.message || 'Could not start conversation', 'error'); return }
    if (workspaceKeyRef.current !== actionWorkspace) return
    await loadChannels()
    if (workspaceKeyRef.current !== actionWorkspace) return
    const member = teamMembers.find(m => m.id === memberId)
    setSelectedChannel({ id: data, name: `dm:${memberId}`, description: member?.full_name || member?.name || 'Direct message', type: 'direct', unread_count: 0, last_message_at: null })
    setShowDirectPicker(false)
  }

  const shareDocument = async (doc: SharedDocument) => {
    if (!selectedChannel || !activeStaff || !businessId || activeStaff.business_id !== businessId || !documents.some((item) => item.id === doc.id)) return
    const actionWorkspace = workspaceKeyRef.current
    const actionChannel = selectedChannel.id
    const { error } = await supabase.from('messages').insert({
      channel_id: selectedChannel.id, sender_id: activeStaff.id,
      content: `Shared document: ${doc.title}`, message_type: 'file',
      shared_document_id: doc.id, shared_document_access: 'view',
    })
    if (workspaceKeyRef.current !== actionWorkspace) return
    if (error) showToast(error.message, 'error')
    else if (selectedChannel?.id === actionChannel) { setShowDocumentPicker(false); showToast('Document shared', 'success') }
  }

  const openSharedDocument = async (docId: string) => {
    const doc = documents.find(d => d.id === docId)
    if (!doc?.file_url) { showToast('This document has no stored file.', 'error'); return }
    const actionWorkspace = workspaceKeyRef.current
    const { data, error } = await supabase.storage.from('documents').createSignedUrl(doc.file_url, 600)
    if (workspaceKeyRef.current !== actionWorkspace) return
    if (error || !data?.signedUrl) { showToast(error?.message || 'Could not open document', 'error'); return }
    window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  const sendMessage = async () => {
    if (!newMessage.trim() || !selectedChannel || !activeStaff || !businessId || activeStaff.business_id !== businessId) return
    const actionWorkspace = workspaceKeyRef.current
    const actionChannel = selectedChannel.id

    const { error } = await supabase.from('messages').insert({
      channel_id: selectedChannel.id,
      sender_id: activeStaff.id,
      content: newMessage.trim(),
      message_type: 'text',
    })

    if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
    if (error) {
      showToast('Failed to send', 'error')
    } else {
      setNewMessage('')
    }
  }

  const createChannel = async () => {
    if (!newChannelName.trim() || !businessId || !activeStaff?.id || activeStaff.business_id !== businessId) return
    const actionWorkspace = workspaceKeyRef.current
    const { data, error } = await supabase
      .from('channels')
      .insert({ 
        name: newChannelName.toLowerCase().replace(/\s+/g, '-'), 
        type: 'public',
        business_id: businessId,
        created_by: activeStaff.id,
      })
      .select()
      .single()

    if (workspaceKeyRef.current !== actionWorkspace) return
    if (error) {
      showToast(error.message, 'error')
    } else {
      // Auto-join the new channel. The channel itself already exists, so a
      // failure here must not be reported as a clean success -- the creator
      // would have a channel they cannot see.
      const { error: joinError } = await supabase
        .from('channel_members')
        .insert({ channel_id: data.id, staff_id: activeStaff.id })
      if (workspaceKeyRef.current !== actionWorkspace) return
      await loadChannels()
      if (workspaceKeyRef.current !== actionWorkspace) return
      setSelectedChannel({ ...data, unread_count: 0, last_message_at: null })
      setNewChannelName('')
      setCreatingChannel(false)
      if (joinError) {
        showToast(`#${data.name} was created, but you could not be added to it. Open it from the list to join.`, 'error')
        return
      }
      showToast(`#${data.name} created!`, 'success')
    }
  }

  const joinChannel = async (channelId: string) => {
    if (!businessId || !activeStaff?.id || activeStaff.business_id !== businessId) return
    const actionWorkspace = workspaceKeyRef.current
    const { error } = await supabase.rpc('join_channel', { p_channel_id: channelId, p_business_id: businessId })
    if (workspaceKeyRef.current !== actionWorkspace) return
    if (error) {
      showToast('Could not join that channel. Please try again.', 'error')
      return
    }
    await loadChannels()
    if (workspaceKeyRef.current !== actionWorkspace) return
    const channel = channels.find((c) => c.id === channelId)
    if (channel) setSelectedChannel(channel)
  }

  const addReaction = async (messageId: string, emoji: string) => {
    if (!selectedChannel || !activeStaff || !businessId || activeStaff.business_id !== businessId) return
    const actionWorkspace = workspaceKeyRef.current
    const actionChannel = selectedChannel.id
    const { error } = await supabase.from('message_reactions').insert({ message_id: messageId, staff_id: activeStaff.id, emoji })
    if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
    if (error) {
      showToast('Could not add that reaction. Please try again.', 'error')
      return
    }
    setShowEmojiPicker(null)
    const { data, error: readError } = await supabase.from('message_reactions')
      .select('staff_id, emoji')
      .eq('message_id', messageId)
    if (readError || workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
    const grouped = new Map<string, { count: number; reacted: boolean }>()
    for (const item of data ?? []) {
      const aggregate = grouped.get(item.emoji) ?? { count: 0, reacted: false }
      aggregate.count += 1
      aggregate.reacted ||= item.staff_id === activeStaff.id
      grouped.set(item.emoji, aggregate)
    }
    setMessages(prev => prev.map(message => message.id === messageId
      ? { ...message, reactions: [...grouped].map(([key, aggregate]) => ({ emoji: key, ...aggregate })) }
      : message))
  }

  const deleteMessage = async (messageId: string) => {
    if (!selectedChannel || !activeStaff || !businessId || activeStaff.business_id !== businessId) return
    const actionWorkspace = workspaceKeyRef.current
    const actionChannel = selectedChannel.id
    const { error } = await supabase.from('messages').delete().eq('id', messageId).eq('channel_id', actionChannel)
    if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
    if (error) { showToast('Could not delete the message. Please try again.', 'error'); return }
    setMessages((prev) => prev.filter((m) => m.id !== messageId))
    showToast('Message deleted', 'info')
  }

  const createTaskFromMessage = async (message: Message) => {
    if (!selectedChannel || !activeStaff || !businessId || activeStaff.business_id !== businessId) return
    if (selectedChannel.id !== message.channel_id || message.message_type === 'system') return
    const actionWorkspace = workspaceKeyRef.current
    const actionChannel = selectedChannel.id
    setConvertingTaskFor(message.id)
    try {
      const title = message.content.trim().slice(0, 160) || 'Follow up from chat'
      const { data, error } = await supabase.rpc('create_task_from_message', {
        p_message_id: message.id,
        p_business_id: businessId,
        p_title: title,
        p_description: message.content,
      })
      if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
      if (error || !data) throw error || new Error('Task creation returned no task id')
      showToast('Task linked to this message', 'success')
    } catch (error) {
      if (workspaceKeyRef.current !== actionWorkspace || selectedChannel?.id !== actionChannel) return
      console.error('Could not create task from chat message:', error)
      showToast('Could not create a task from this message. Please try again.', 'error')
    } finally {
      if (workspaceKeyRef.current === actionWorkspace) setConvertingTaskFor(null)
    }
  }

  const formatTime = (dateStr: string) => {
    const date = new Date(dateStr)
    return formatTimeLib(date)
  }

  const formatDate = (dateStr: string) => {
    const date = new Date(dateStr)
    const today = new Date()
    if (date.toDateString() === today.toDateString()) return 'Today'
    const yesterday = new Date(today)
    yesterday.setDate(yesterday.getDate() - 1)
    if (date.toDateString() === yesterday.toDateString()) return 'Yesterday'
    return formatDateLib(date, { month: 'short', day: 'numeric' })
  }

  // Group messages by date
  const groupedMessages: { date: string; messages: Message[] }[] = []
  let lastDate = ''
  messages.forEach((msg) => {
    const msgDate = formatDate(msg.created_at)
    if (msgDate !== lastDate) {
      groupedMessages.push({ date: msgDate, messages: [msg] })
      lastDate = msgDate
    } else {
      groupedMessages[groupedMessages.length - 1].messages.push(msg)
    }
  })

  return (
    <div className="av-full-height av-full-height-app flex">
      {/* Channel List */}
      <div
        ref={channelListRef}
        className={`w-64 bg-[var(--av-surface)] border-r border-[var(--av-border-strong)]/[0.06] flex flex-col ${
          selectedChannel ? 'hidden md:flex' : 'flex'
        }`}
      >
        <div className="p-4 border-b border-[var(--av-border-strong)]/[0.06]">
          <h2 className="text-sm font-semibold text-[var(--av-text)]">Channels</h2>
        </div>

        <div className="flex-1 overflow-y-auto py-2">
          {channels.map((channel) => (
            <button
              key={channel.id}
              onClick={() => {
                setSelectedChannel(channel)
                joinChannel(channel.id)
              }}
              className={`w-full px-4 py-2 flex items-center gap-2 text-sm transition ${
                selectedChannel?.id === channel.id
                  ? 'bg-[var(--av-primary-subtle)] text-[var(--av-text)]'
                  : 'text-[var(--av-text)]/60 hover:bg-[var(--av-surface-3)]'
              }`}
            >
              <Hash size={16} className="shrink-0" />
              <span className="flex-1 text-left truncate">{channel.name}</span>
              {channel.unread_count > 0 && (
                <span className="w-5 h-5 rounded-full bg-[var(--av-primary)] text-white text-xs flex items-center justify-center">
                  {channel.unread_count > 9 ? '9+' : channel.unread_count}
                </span>
              )}
            </button>
          ))}
        </div>

        <div className="p-3 border-t border-[var(--av-border-strong)]/[0.06]">
          <button onClick={() => setShowDirectPicker(true)} className="flex items-center gap-2 text-xs text-[var(--av-text)] mb-3"><Users size={14}/> New direct message</button>
          {creatingChannel ? (
            <div className="flex gap-2">
              <input
                value={newChannelName}
                onChange={(e) => setNewChannelName(e.target.value)}
                placeholder="channel-name"
                className="flex-1 rounded-lg border border-[var(--av-border)] px-2 py-1 text-sm text-[var(--av-text)] bg-[var(--av-surface)] placeholder:text-[var(--av-text)]/40"
                autoFocus
                onKeyDown={(e) => e.key === 'Enter' && createChannel()}
              />
              <button onClick={createChannel} className="text-xs text-[var(--av-text)]">
                Create
              </button>
            </div>
          ) : (
            <button
              onClick={() => setCreatingChannel(true)}
              className="flex items-center gap-2 text-xs text-[var(--av-text)] hover:text-[var(--av-text)]/60 transition"
            >
              <Plus size={14} />
              Add channel
            </button>
          )}
        </div>
      </div>

      {/* Chat Area */}
      {selectedChannel ? (
        <div className="flex-1 flex flex-col min-w-0">
          {/* Header */}
          <div className="px-4 py-3 border-b border-[var(--av-border-strong)]/[0.06] bg-[var(--av-surface)] flex items-center gap-3">
            <button
              onClick={() => setSelectedChannel(null)}
              className="md:hidden p-1 hover:bg-black/[0.05] rounded"
            >
              <ArrowLeft size={20} />
            </button>
            <div className="flex items-center gap-2">
              <Hash size={18} className="text-[var(--av-text)]" />
              <span className="font-medium text-[var(--av-text)]">{selectedChannel.type === 'direct' ? (selectedChannel.description || 'Direct message') : selectedChannel.name}</span>
            </div>
            <div className="ml-auto flex items-center gap-1">
              <button onClick={() => setShowDocumentPicker(true)} className="p-2 rounded-lg hover:bg-[var(--av-surface-3)]" title="Share document"><Paperclip size={17} /></button>
            </div>
            {selectedChannel.description && (
              <span className="text-sm text-[var(--av-text)] hidden md:inline">— {selectedChannel.description}</span>
            )}
          </div>

          {/* Messages */}
          <div className="flex-1 overflow-y-auto px-4 py-4 space-y-4">
            {loading ? (
              <div className="flex items-center justify-center h-full text-[var(--av-text)]">
                Loading messages...
              </div>
            ) : messages.length === 0 ? (
              <div className="flex flex-col items-center justify-center h-full text-[var(--av-text)]">
                <Hash size={48} className="mb-3 opacity-20" />
                <p className="text-sm">No messages yet</p>
                <p className="text-xs mt-1">Be the first to say something!</p>
              </div>
            ) : (
              groupedMessages.map((group) => (
                <div key={group.date}>
                  <div className="flex items-center gap-4 my-4">
                    <div className="flex-1 h-px bg-black/[0.06]" />
                    <span className="text-xs text-[var(--av-text)] font-medium">{group.date}</span>
                    <div className="flex-1 h-px bg-black/[0.06]" />
                  </div>
                  {group.messages.map((msg) => (
                    <div key={msg.id} className="group py-1">
                      {msg.message_type === 'system' ? (
                        <div className="text-center text-xs text-[var(--av-text)] my-2">
                          {msg.content}
                        </div>
                      ) : (
                        <div className="flex items-start gap-3 hover:bg-black/[0.01] px-2 py-1 -mx-2 rounded group-hover:bg-[var(--av-surface-3)]">
                          <div className="w-9 h-9 rounded-full avenize-gradient flex items-center justify-center text-white text-sm font-medium shrink-0">
                            {(msg.sender_name ?? 'U').charAt(0).toUpperCase()}
                          </div>
                          <div className="flex-1 min-w-0">
                            <div className="flex items-baseline gap-2">
                              <span className="text-sm font-medium text-[var(--av-text)]">
                                {msg.sender_name}
                              </span>
                              <span className="text-xs text-[var(--av-text)]">{formatTime(msg.created_at)}</span>
                              {msg.sender_id === activeStaff?.id && (
                                <button
                                  onClick={() => deleteMessage(msg.id)}
                                  className="opacity-0 group-hover:opacity-100 text-xs text-[var(--av-danger)] hover:text-[var(--av-danger)] transition"
                                >
                                  <Trash2 size={12} />
                                </button>
                              )}
                            </div>
                            <p className="text-sm text-[var(--av-text)] break-words">{msg.content}</p>
                            {msg.reactions && msg.reactions.length > 0 && (
                              <div className="flex flex-wrap gap-1 mt-2">
                                {msg.reactions.map(reaction => (
                                  <span key={reaction.emoji} className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-xs border ${reaction.reacted ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)]' : 'border-[var(--av-border)] bg-[var(--av-surface)]'}`}>
                                    {reaction.emoji} {reaction.count}
                                  </span>
                                ))}
                              </div>
                            )}
                            {msg.shared_document_id && (
                              <button onClick={() => void openSharedDocument(msg.shared_document_id!)} className="mt-2 flex items-center gap-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-left hover:bg-[var(--av-surface-3)]">
                                <span className="w-9 h-9 rounded-lg bg-[var(--av-primary-soft)] text-[var(--av-primary)] flex items-center justify-center"><FileText size={16} /></span>
                                <span><span className="block text-sm font-medium">{documents.find(d => d.id === msg.shared_document_id)?.title || 'Shared document'}</span><span className="text-xs text-[var(--av-text-secondary)]">{msg.shared_document_access || 'view'} · Open document</span></span><ExternalLink size={14} className="ml-auto" />
                              </button>
                            )}
                            <div className="flex items-center gap-1 mt-1">
                              {msg.message_type !== 'system' && (
                                <button
                                  onClick={() => void createTaskFromMessage(msg)}
                                  disabled={convertingTaskFor === msg.id || !activeStaff || !businessId}
                                  title="Create task from message"
                                  className="text-xs text-[var(--av-text)] hover:text-[var(--av-primary)] disabled:opacity-50 transition"
                                >
                                  <ListTodo size={14} />
                                </button>
                              )}
                              <button
                                onClick={() => setShowEmojiPicker(showEmojiPicker === msg.id ? null : msg.id)}
                                className="text-xs text-[var(--av-text)] hover:text-[var(--av-text)] transition"
                              >
                                <Smile size={14} />
                              </button>
                              {showEmojiPicker === msg.id && (
                                <div className="absolute bg-[var(--av-surface-elevated)] rounded-lg shadow-lg p-1 flex gap-0.5 z-10">
                                  {EMOJIS.map((emoji) => (
                                    <button
                                      key={emoji}
                                      onClick={() => addReaction(msg.id, emoji)}
                                      className="p-1 hover:bg-black/[0.05] rounded text-sm"
                                    >
                                      {emoji}
                                    </button>
                                  ))}
                                </div>
                              )}
                            </div>
                          </div>
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              ))
            )}
            <div ref={messagesEndRef} />
          </div>

          {/* Composer */}
          <div className="p-4 border-t border-[var(--av-border-strong)]/[0.06] bg-[var(--av-surface)]">
            <div className="flex items-end gap-3">
              <div className="flex-1 relative">
                <textarea
                  value={newMessage}
                  onChange={(e) => setNewMessage(e.target.value)}
                  placeholder={`Message #${selectedChannel.name}`}
                  className="w-full resize-none rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text)] bg-[var(--av-surface)] placeholder:text-[var(--av-text)]/40 focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
                  rows={1}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && !e.shiftKey) {
                      e.preventDefault()
                      sendMessage()
                    }
                  }}
                  onInput={(e) => {
                    const target = e.target as HTMLTextAreaElement
                    target.style.height = 'auto'
                    target.style.height = Math.min(target.scrollHeight, 120) + 'px'
                  }}
                />
              </div>
              <button
                onClick={sendMessage}
                disabled={!newMessage.trim()}
                className="p-3 rounded-xl avenize-gradient text-white disabled:opacity-50 disabled:cursor-not-allowed hover:opacity-90 transition"
              >
                <Send size={18} />
              </button>
            </div>
            <p className="text-xs text-[var(--av-text)] mt-2">Press Enter to send, Shift+Enter for new line</p>
          </div>
        </div>
      ) : (
        // No channel selected
        <div className="flex-1 flex items-center justify-center bg-[#F8F9FA]">
          <div className="text-center">
            <Hash size={64} className="mx-auto mb-4 text-[var(--av-text)]/40" />
            <h2 className="text-lg font-medium text-[var(--av-text)]">Welcome to Avenize Chat</h2>
            <p className="text-sm text-[var(--av-text)] mt-1">Select a channel or create a new one</p>
            <button
              onClick={() => setCreatingChannel(true)}
              className="mt-4 rounded-lg avenize-gradient text-white px-4 py-2 text-sm font-medium hover:opacity-90 transition flex items-center gap-2 mx-auto"
            >
              <Plus size={16} />
              Create channel
            </button>
          </div>
        </div>
      )}

      {showDirectPicker && (
        <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4"><div className="w-full max-w-md bg-[var(--av-surface)] rounded-2xl p-5 shadow-2xl"><div className="flex items-center justify-between mb-4"><div><h3 className="font-semibold">New direct message</h3><p className="text-xs text-[var(--av-text-secondary)]">Choose a person in your business.</p></div><button onClick={() => setShowDirectPicker(false)}><X size={18}/></button></div><div className="space-y-1 max-h-80 overflow-y-auto">{teamMembers.filter(m => m.id !== activeStaff?.id).map(m => <button key={m.id} onClick={() => void startDirectMessage(m.id)} className="w-full flex items-center gap-3 p-3 rounded-xl text-left hover:bg-[var(--av-surface-3)]"><Avatar name={m.full_name || m.name || 'User'} src={m.avatar_url || undefined} size={36} /><div><div className="text-sm font-medium">{m.full_name || m.name}</div><div className="text-xs text-[var(--av-text-secondary)]">{m.email || ''}</div></div></button>)}</div></div></div>
      )}

      {showDocumentPicker && selectedChannel && (
        <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4"><div className="w-full max-w-md bg-[var(--av-surface)] rounded-2xl p-5 shadow-2xl"><div className="flex items-center justify-between mb-4"><div><h3 className="font-semibold">Share a document</h3><p className="text-xs text-[var(--av-text-secondary)]">The document will appear inside this conversation.</p></div><button onClick={() => setShowDocumentPicker(false)}><X size={18}/></button></div><div className="space-y-1 max-h-80 overflow-y-auto">{documents.length === 0 ? <div className="py-8 text-center text-sm text-[var(--av-text-secondary)]">No active company documents yet.</div> : documents.map(d => <button key={d.id} onClick={() => void shareDocument(d)} className="w-full flex items-center gap-3 p-3 rounded-xl text-left hover:bg-[var(--av-surface-3)]"><FileText size={18} className="text-[var(--av-primary)]"/><div><div className="text-sm font-medium">{d.title}</div><div className="text-xs text-[var(--av-text-secondary)]">{d.document_type || 'Document'} · View</div></div></button>)}</div></div></div>
      )}

      {/* Contextual Feature Suggestions */}
      <FeatureSuggestions suggestions={[
        { label: 'Tasks', path: '/app/tasks', description: 'Create tasks from chat' },
        { label: 'Calendar', path: '/app/calendar', description: 'Schedule meetings' },
        { label: 'People', path: '/app/people', description: 'Invite team' },
      ]} />
    </div>
  )
}
