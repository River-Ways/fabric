import { formatTime as formatTimeLib, formatDate as formatDateLib } from '../lib/format'
import { useEffect, useState, useRef, useCallback } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import FeatureSuggestions from '../components/FeatureSuggestions'
import { Avatar } from '../components/ImageComponents'
import { Send, Hash, Plus, ArrowLeft, Smile, Trash2, Paperclip, Users, FileText, ExternalLink, X, Search, Pin } from 'lucide-react'
import { extractChatMentionUserIds } from '../lib/chatMentions'
import { summarizeChatPresenceSessions } from '../lib/chatPresence'

type Channel = {
  id: string
  name: string
  description: string | null
  type: 'public' | 'private' | 'direct'
  is_announcement?: boolean
  unread_count: number
  last_message_at: string | null
}

type MessageAttachment = { id: string; message_id: string | null; object_path: string; file_name: string; mime_type: string; size_bytes: number }

type Message = {
  id: string
  channel_id: string
  sender_id: string | null
  sender_name?: string
  content: string
  message_type: 'text' | 'system' | 'file' | 'announcement'
  parent_id: string | null
  created_at: string
  reactions?: Reaction[]
  shared_document_id?: string | null
  shared_document_access?: string | null
  shared_document_expires_at?: string | null
  mentions?: string[]
  attachments?: MessageAttachment[]
}

type Reaction = {
  emoji: string
  count: number
  reacted: boolean
}

type StaffMember = {
  id: string
  user_id: string | null
  full_name: string | null
  name: string
  email?: string | null
  avatar_url?: string | null
}

type SharedDocument = { id: string; title: string; file_url: string | null; document_type: string | null }\ntype OrgChannelOption = { id: string; name: string }

const EMOJIS = ['👍', '❤️', '😂', '😮', '😢', '🙏']

export default function Chat() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const canPublishAnnouncements = ['owner', 'admin', 'manager'].includes(staff?.role ?? '')
  const [channels, setChannels] = useState<Channel[]>([])
  const [selectedChannel, setSelectedChannel] = useState<Channel | null>(null)
  const [messages, setMessages] = useState<Message[]>([])
  const [pinnedMessages, setPinnedMessages] = useState<Array<{ message_id: string; pinned_by_staff_id: string; content: string; created_at: string }>>([])
  const [pinningMessageIds, setPinningMessageIds] = useState<string[]>([])
  const [showPinnedMessages, setShowPinnedMessages] = useState(false)
  const [newMessage, setNewMessage] = useState('')
  const [onlineClientCount, setOnlineClientCount] = useState(0)
  const [typingClientCount, setTypingClientCount] = useState(0)
  const presenceChannelRef = useRef<any>(null)
  const presenceClientKeyRef = useRef<string | null>(null)
  const typingStartTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null)
  const typingStopTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null)
  const [uploadingAttachment, setUploadingAttachment] = useState(false)
  const [cleaningAttachments, setCleaningAttachments] = useState(false)
  const attachmentInputRef = useRef<HTMLInputElement>(null)
  const [replyTo, setReplyTo] = useState<Message | null>(null)
  const [loading, setLoading] = useState(true)
  const [creatingChannel, setCreatingChannel] = useState(false)
  const [newChannelName, setNewChannelName] = useState('')
  const [newChannelType, setNewChannelType] = useState<'public' | 'announcement'>('public')
  const [showDirectPicker, setShowDirectPicker] = useState(false)
  const [showGroupPicker, setShowGroupPicker] = useState(false)\n  const [showOrgChannelPicker, setShowOrgChannelPicker] = useState(false)\n  const [orgChannelScope, setOrgChannelScope] = useState<'team' | 'department'>('team')\n  const [orgChannelTargetId, setOrgChannelTargetId] = useState('')\n  const [creatingOrgChannel, setCreatingOrgChannel] = useState(false)\n  const [orgTeams, setOrgTeams] = useState<OrgChannelOption[]>([])\n  const [orgDepartments, setOrgDepartments] = useState<OrgChannelOption[]>([])
  const [groupName, setGroupName] = useState('')
  const [selectedGroupMembers, setSelectedGroupMembers] = useState<string[]>([])
  const [creatingGroup, setCreatingGroup] = useState(false)
  const [showDocumentPicker, setShowDocumentPicker] = useState(false)
  const [teamMembers, setTeamMembers] = useState<StaffMember[]>([])
  const [documents, setDocuments] = useState<SharedDocument[]>([])
  const [showMessageSearch, setShowMessageSearch] = useState(false)
  const [messageSearchQuery, setMessageSearchQuery] = useState('')
  const [messageSearchResults, setMessageSearchResults] = useState<Array<Message & { sender_name: string; channel_name: string; channel_description: string | null; channel_type: Channel['type']; channel_is_announcement: boolean }>>([])
  const [searchingMessages, setSearchingMessages] = useState(false)
  const [focusedMessageId, setFocusedMessageId] = useState<string | null>(null)
  const [showEmojiPicker, setShowEmojiPicker] = useState<string | null>(null)
  const [showMentionPicker, setShowMentionPicker] = useState(false)
  const [mentionQuery, setMentionQuery] = useState('')
  const [mentionStartIndex, setMentionStartIndex] = useState(-1)
  const [selectedMentionIndex, setSelectedMentionIndex] = useState(0)
  const messagesEndRef = useRef<HTMLDivElement>(null)
  const messageInputRef = useRef<HTMLTextAreaElement>(null)
  const channelListRef = useRef<HTMLDivElement>(null)

  const scrollToBottom = useCallback(() => {
    messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [])

  const markChannelRead = useCallback(async (channelId: string) => {
    if (!staff?.id) return
    const { error } = await supabase.from('channel_reads').upsert({
      channel_id: channelId,
      staff_id: staff.id,
      last_read_at: new Date().toISOString(),
    }, { onConflict: 'channel_id,staff_id' })

    if (error) {
      console.error('Failed to save channel read state:', error)
      return
    }
    setChannels((previous) => previous.map((channel) =>
      channel.id === channelId ? { ...channel, unread_count: 0 } : channel
    ))
  }, [staff?.id])

  const loadChannels = async () => {
    // Requires a business; otherwise there's nothing to load.
    if (!staff?.business_id) {
      setLoading(false)
      return
    }

    try {
      const { data } = await supabase.rpc('get_my_channels')
      if (data && Array.isArray(data) && data.length > 0) {
        const channelIds = data.map((channel: Channel) => channel.id)
        const { data: channelMeta } = await supabase
          .from('channels')
          .select('id,is_announcement')
          .in('id', channelIds)
        const announcementFlags = new Map((channelMeta ?? []).map((channel) => [channel.id, channel.is_announcement]))
        setChannels((data as Channel[]).map((channel) => ({
          ...channel,
          is_announcement: announcementFlags.get(channel.id) ?? false,
        })))
      } else {
        // Fallback to querying channels table directly
        const { data: channelData } = await supabase
          .from('channels')
          .select('*')
          .eq('business_id', staff.business_id)
          .order('created_at', { ascending: true })
        
        setChannels((channelData as Channel[]) ?? [])
      }
    } catch (err) {
      console.error('Failed to load channels:', err)
      setChannels([])
    }
    const [{ data: team }, { data: docs }, { data: teams }, { data: departments }] = await Promise.all([
      supabase.from('staff').select('id,user_id,full_name,name,email,avatar_url').eq('business_id', staff.business_id).eq('is_active', true).order('name'),
      supabase.from('company_documents').select('id,title,file_url,document_type').eq('business_id', staff.business_id).eq('status', 'active').order('title'),
      supabase.from('teams').select('id,name').eq('business_id', staff.business_id).eq('is_active', true).order('name'),
      supabase.from('departments').select('id,name').eq('business_id', staff.business_id).eq('is_active', true).order('name'),
    ])
    setTeamMembers((team ?? []) as StaffMember[])
    setDocuments((docs ?? []) as SharedDocument[])
    setOrgTeams((teams ?? []) as OrgChannelOption[])
    setOrgDepartments((departments ?? []) as OrgChannelOption[])
    setLoading(false)
  }

  const loadMessages = async (channelId: string, focusMessageId?: string | null) => {
    setLoading(true)

    try {
      // Load the latest 100 root messages, then load every reply for those
      // roots. A single 100-row query can split a thread and hide its replies.
      const { data: rootMessagesData, error: rootMessagesError } = await supabase
        .from('messages')
        .select('*')
        .eq('channel_id', channelId)
        .is('parent_id', null)
        .order('created_at', { ascending: false })
        .limit(100)

      if (rootMessagesError) throw rootMessagesError

      const rootMessages = rootMessagesData ?? []

      // Search can target a message older than the latest page. Include its
      // root so the selected result remains visible with its thread context.
      if (focusMessageId) {
        const { data: focusedMessage } = await supabase
          .from('messages')
          .select('*')
          .eq('id', focusMessageId)
          .eq('channel_id', channelId)
          .maybeSingle()

        if (focusedMessage) {
          const rootId = focusedMessage.parent_id ?? focusedMessage.id
          if (!rootMessages.some((message) => message.id === rootId)) {
            const { data: focusedRoot } = await supabase
              .from('messages')
              .select('*')
              .eq('id', rootId)
              .eq('channel_id', channelId)
              .maybeSingle()
            if (focusedRoot) rootMessages.push(focusedRoot)
          }
        }
      }

      const rootMessageIds = rootMessages.map((message) => message.id)
      let replyMessages: typeof rootMessages = []

      if (rootMessageIds.length > 0) {
        const { data: replyData, error: replyError } = await supabase
          .from('messages')
          .select('*')
          .eq('channel_id', channelId)
          .in('parent_id', rootMessageIds)
          .order('created_at', { ascending: true })

        if (replyError) throw replyError
        replyMessages = replyData ?? []
      }

      const messagesData = [...rootMessages, ...replyMessages]
        .sort((a, b) => new Date(a.created_at).getTime() - new Date(b.created_at).getTime())

      // Enrich with sender names
      const { data: staffData } = await supabase.from('staff').select('id, full_name, name')
      const staffMap = new Map((staffData ?? []).map((s: StaffMember) => [s.id, s.full_name ?? s.name]))

      const enrichedMessages = (messagesData ?? []).map((m: any) => ({
        ...m,
        sender_name: m.sender_id ? staffMap.get(m.sender_id) : 'Avenize',
      }))

      const messageIds = enrichedMessages.map((message: any) => message.id)
      const attachmentResult = messageIds.length
        ? await supabase.from('message_attachments').select('id,message_id,object_path,file_name,mime_type,size_bytes').in('message_id', messageIds)
        : { data: [], error: null }
      if (attachmentResult.error) throw attachmentResult.error
      const attachmentsByMessage = new Map<string, MessageAttachment[]>()
      ;(attachmentResult.data ?? []).forEach((attachment: MessageAttachment) => {
        if (!attachment.message_id) return
        const current = attachmentsByMessage.get(attachment.message_id) ?? []
        current.push(attachment)
        attachmentsByMessage.set(attachment.message_id, current)
      })
      setMessages(enrichedMessages.map((message: any) => ({ ...message, attachments: attachmentsByMessage.get(message.id) ?? [] })) as Message[])
      const pinResult = await supabase.from('channel_message_pins').select('message_id,pinned_by_staff_id').eq('channel_id', channelId)
      if (pinResult.error) throw pinResult.error
      const pinRows = pinResult.data ?? []
      const pinnedMessageIds = pinRows.map((pin) => pin.message_id)
      const pinnedContentResult = pinnedMessageIds.length
        ? await supabase.from('messages').select('id,content,created_at').in('id', pinnedMessageIds)
        : { data: [], error: null }
      if (pinnedContentResult.error) throw pinnedContentResult.error
      const pinnedContent = new Map((pinnedContentResult.data ?? []).map((message) => [message.id, message]))
      setPinnedMessages(pinRows.flatMap((pin) => {
        const message = pinnedContent.get(pin.message_id)
        return message ? [{ ...pin, content: message.content, created_at: message.created_at }] : []
      }))
      await markChannelRead(channelId)
    } catch (err) {
      console.error('Failed to load messages:', err)
      setMessages([])
    }
    setLoading(false)
    setTimeout(scrollToBottom, 100)
  }

  useEffect(() => {
    loadChannels()
  }, [staff?.business_id])

  useEffect(() => {
    if (!selectedChannel) return
    setReplyTo(null)
    loadMessages(selectedChannel.id, focusedMessageId)

    // Subscribe to new messages
    const channel = supabase
      .channel(`chat:${selectedChannel.id}`)
      .on('postgres_changes', {
        event: 'INSERT',
        schema: 'public',
        table: 'messages',
        filter: `channel_id=eq.${selectedChannel.id}`,
      }, async (payload) => {
        const newMsg = payload.new as any
        // Enrich sender name
        const { data: senderData } = await supabase
          .from('staff')
          .select('full_name, name')
          .eq('id', newMsg.sender_id)
          .maybeSingle()
        const enriched = {
          ...newMsg,
          sender_name: senderData?.full_name ?? senderData?.name ?? 'Unknown',
        }

        // A reply can target an older root that is outside the latest 100
        // root messages. Fetch that root so the reply stays visible in context.
        let missingParent: Message | null = null
        if (newMsg.parent_id) {
          const { data: parentData } = await supabase
            .from('messages')
            .select('*')
            .eq('id', newMsg.parent_id)
            .maybeSingle()

          if (parentData) {
            const { data: parentSender } = await supabase
              .from('staff')
              .select('full_name, name')
              .eq('id', parentData.sender_id)
              .maybeSingle()
            missingParent = {
              ...parentData,
              sender_name: parentSender?.full_name ?? parentSender?.name ?? 'Unknown',
            } as Message
          }
        }

        setMessages((prev) => {
          const next = [...prev]
          if (missingParent && !next.some((message) => message.id === missingParent!.id)) {
            next.push(missingParent)
          }
          if (!next.some((message) => message.id === enriched.id)) {
            next.push(enriched as Message)
          }
          return next.sort((a, b) => new Date(a.created_at).getTime() - new Date(b.created_at).getTime())
        })
        void markChannelRead(selectedChannel.id)
        setTimeout(scrollToBottom, 100)
      })
      .subscribe()

    return () => {
      supabase.removeChannel(channel)
    }
  }, [selectedChannel?.id, focusedMessageId, markChannelRead])

  // Presence payload fields are client supplied. Use an opaque per-tab key and
  // show session counts only; never trust payload metadata as a staff identity.
  useEffect(() => {
    if (!selectedChannel?.id || !staff?.id) {
      setOnlineClientCount(0)
      setTypingClientCount(0)
      return
    }
    const presenceClientKey = presenceClientKeyRef.current ?? (presenceClientKeyRef.current = crypto.randomUUID())
    const presenceChannel = supabase.channel('chat-presence:' + selectedChannel.id, {
      config: { private: true, presence: { enabled: true, key: presenceClientKey } },
    })
    presenceChannelRef.current = presenceChannel
    presenceChannel.on('presence', { event: 'sync' }, () => {
      const counts = summarizeChatPresenceSessions(presenceChannel.presenceState(), presenceClientKey)
      setOnlineClientCount(counts.activeSessionCount)
      setTypingClientCount(counts.typingSessionCount)
    })
    presenceChannel.subscribe(async (status) => {
      if (status === 'SUBSCRIBED') {
        const result = await presenceChannel.track({ online_at: new Date().toISOString(), is_typing: false })
        if (result !== 'ok') console.warn('Chat presence could not be published:', result)
      }
    })
    return () => {
      presenceChannelRef.current = null
      if (typingStartTimerRef.current) clearTimeout(typingStartTimerRef.current)
      if (typingStopTimerRef.current) clearTimeout(typingStopTimerRef.current)
      setOnlineClientCount(0)
      setTypingClientCount(0)
      void supabase.removeChannel(presenceChannel)
    }
  }, [selectedChannel?.id, staff?.id])

  const searchMessages = async () => {
    const query = messageSearchQuery.trim()
    if (!query) {
      setMessageSearchResults([])
      return
    }

    setSearchingMessages(true)
    try {
      // RLS scopes this query to messages the caller can actually read.
      const escapedQuery = query.replace(/[%_]/g, (character) => String.fromCharCode(92) + character)
      const { data, error } = await supabase
        .from('messages')
        .select('*')
        .ilike('content', `%${escapedQuery}%`)
        .order('created_at', { ascending: false })
        .limit(50)

      if (error) throw error
      const rows = data ?? []
      const channelIds = [...new Set(rows.map((message) => message.channel_id))]
      const senderIds = [...new Set(rows.map((message) => message.sender_id).filter((id): id is string => typeof id === 'string'))]
      const [{ data: channelRows, error: channelError }, { data: senders }] = await Promise.all([
        channelIds.length
          ? supabase.from('channels').select('id,name,description,type,is_announcement').in('id', channelIds)
          : Promise.resolve({ data: [], error: null }),
        senderIds.length
          ? supabase.from('staff').select('id,full_name,name').in('id', senderIds)
          : Promise.resolve({ data: [] }),
      ])
      if (channelError) throw channelError
      const channelMap = new Map((channelRows ?? []).map((channel) => [channel.id, channel]))
      const senderMap = new Map((senders ?? []).map((sender) => [sender.id, sender.full_name ?? sender.name ?? 'Unknown']))
      setMessageSearchResults(rows.flatMap((message) => {
        const channel = channelMap.get(message.channel_id)
        if (!channel) return []
        return [{
          ...message,
          sender_name: message.sender_id ? senderMap.get(message.sender_id) ?? 'Unknown' : 'Unknown',
          channel_name: channel.name,
          channel_description: channel.description,
          channel_type: channel.type,
          channel_is_announcement: channel.is_announcement,
        }]
      }) as Array<Message & { sender_name: string; channel_name: string; channel_description: string | null; channel_type: Channel['type']; channel_is_announcement: boolean }>)
    } catch (error) {
      console.error('Message search failed:', error)
      showToast('Could not search messages. Please try again.', 'error')
      setMessageSearchResults([])
    } finally {
      setSearchingMessages(false)
    }
  }
  const startDirectMessage = async (memberId: string) => {
    if (!staff?.business_id || memberId === staff.id) return
    const { data, error } = await supabase.rpc('create_direct_channel', { p_other_staff_id: memberId })
    if (error || !data) { showToast(error?.message || 'Could not start conversation', 'error'); return }
    await loadChannels()
    const member = teamMembers.find(m => m.id === memberId)
    setSelectedChannel({ id: data, name: `dm:${memberId}`, description: member?.full_name || member?.name || 'Direct message', type: 'direct', unread_count: 0, last_message_at: null })
    setShowDirectPicker(false)
  }

  const createGroupConversation = async () => {
    if (!staff?.business_id || !groupName.trim() || selectedGroupMembers.length === 0 || creatingGroup) return

    setCreatingGroup(true)
    try {
      const { data, error } = await supabase.rpc('create_private_channel', {
        p_name: groupName.trim(),
        p_member_ids: selectedGroupMembers,
      })
      if (error || !data) {
        showToast(error?.message || 'Could not create the group conversation.', 'error')
        return
      }

      const { data: channelData, error: channelError } = await supabase
        .from('channels')
        .select('id, name, description, type')
        .eq('id', data)
        .single()

      if (channelError || !channelData) {
        await loadChannels()
        showToast('The group was created, but it could not be opened. Refresh the channel list and try again.', 'error')
        return
      }

      await loadChannels()
      setSelectedChannel({
        ...channelData,
        unread_count: 0,
        last_message_at: null,
      } as Channel)
      setShowGroupPicker(false)
      setGroupName('')
      setSelectedGroupMembers([])
      showToast('Private group conversation created.', 'success')
    } catch (error) {
      console.error('Failed to create private group conversation:', error)
      showToast('Could not create the group conversation. Please try again.', 'error')
    } finally {
      setCreatingGroup(false)
    }
  }

  const createOrgChannel = async () => {
    if (!orgChannelTargetId || creatingOrgChannel) return
    setCreatingOrgChannel(true)
    try {
      const rpc = orgChannelScope === 'team' ? 'create_team_channel' : 'create_department_channel'
      const args = orgChannelScope === 'team' ? { p_team_id: orgChannelTargetId } : { p_department_id: orgChannelTargetId }
      const { data, error } = await supabase.rpc(rpc, args)
      if (error || !data) {
        showToast(error?.message || 'Could not create the organization channel.', 'error')
        return
      }
      await loadChannels()
      const { data: channelData, error: channelError } = await supabase
        .from('channels').select('id,name,description,type').eq('id', data).single()
      if (channelError || !channelData) {
        showToast('The channel was created, but could not be opened. Refresh the channel list.', 'error')
        return
      }
      setSelectedChannel({ ...channelData, unread_count: 0, last_message_at: null } as Channel)
      setShowOrgChannelPicker(false)
      setOrgChannelTargetId('')
      showToast('Organization channel opened.', 'success')
    } catch (error) {
      console.error('Failed to create organization channel:', error)
      showToast('Could not create the organization channel.', 'error')
    } finally {
      setCreatingOrgChannel(false)
    }
  }

  const shareDocument = async (doc: SharedDocument) => {
    if (!selectedChannel || !staff) return
    const { error } = await supabase.from('messages').insert({
      channel_id: selectedChannel.id, sender_id: staff.id,
      content: `Shared document: ${doc.title}`, message_type: 'file',
      shared_document_id: doc.id, shared_document_access: 'view',
    })
    if (error) showToast(error.message, 'error')
    else { setShowDocumentPicker(false); showToast('Document shared', 'success') }
  }

  const openSharedDocument = async (docId: string) => {
    const doc = documents.find(d => d.id === docId)
    if (!doc?.file_url) { showToast('This document has no stored file.', 'error'); return }
    const { data, error } = await supabase.storage.from('documents').createSignedUrl(doc.file_url, 600)
    if (error || !data?.signedUrl) { showToast(error?.message || 'Could not open document', 'error'); return }
    window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  const handleMessageChange = (value: string, cursor: number) => {
    setNewMessage(value)
    if (typingStartTimerRef.current) clearTimeout(typingStartTimerRef.current)
    if (typingStopTimerRef.current) clearTimeout(typingStopTimerRef.current)
    if (!value.trim()) {
      if (presenceChannelRef.current && staff?.id) void presenceChannelRef.current.track({ is_typing: false, typing_at: new Date().toISOString() })
    } else {
      typingStartTimerRef.current = setTimeout(() => {
        if (presenceChannelRef.current && staff?.id) void presenceChannelRef.current.track({ is_typing: true, typing_at: new Date().toISOString() })
      }, 250)
      typingStopTimerRef.current = setTimeout(() => {
        if (presenceChannelRef.current && staff?.id) void presenceChannelRef.current.track({ is_typing: false, typing_at: new Date().toISOString() })
      }, 1800)
    }
    const textBeforeCursor = value.slice(0, cursor)
    const match = textBeforeCursor.match(/(^|\s)@([^\s@]*)$/)
    if (!match) {
      setShowMentionPicker(false)
      return
    }
    setMentionQuery(match[2])
    setMentionStartIndex(cursor - match[2].length - 1)
    setSelectedMentionIndex(0)
    setShowMentionPicker(true)
  }

  const insertMessageMention = (member: StaffMember) => {
    const input = messageInputRef.current
    const caret = input?.selectionStart ?? newMessage.length
    const before = newMessage.slice(0, mentionStartIndex)
    const after = newMessage.slice(caret)
    const label = member.full_name || member.name
    const insertion = `@${label} `
    const nextMessage = before + insertion + after
    const nextCaret = before.length + insertion.length

    setNewMessage(nextMessage)
    setShowMentionPicker(false)
    requestAnimationFrame(() => {
      input?.focus()
      input?.setSelectionRange(nextCaret, nextCaret)
    })
  }

  const getMentionableMembers = () => teamMembers.filter((member) => {
    if (member.id === staff?.id || !member.user_id) return false
    const label = (member.full_name || member.name).trim().toLowerCase()
    return teamMembers.filter((candidate) =>
      (candidate.full_name || candidate.name).trim().toLowerCase() === label
    ).length === 1
  })

  const sendMessage = async () => {
    if (!newMessage.trim() || !selectedChannel || !staff) return
    if (selectedChannel.is_announcement && !replyTo && !canPublishAnnouncements) {
      showToast('Only owners, admins, and managers can publish announcements.', 'error')
      return
    }

    const mentionedUserIds = extractChatMentionUserIds(newMessage, getMentionableMembers())
    const { error } = await supabase.from('messages').insert({
      channel_id: selectedChannel.id,
      sender_id: staff.id,
      content: newMessage.trim(),
      message_type: selectedChannel.is_announcement && !replyTo ? 'announcement' : 'text',
      parent_id: replyTo?.id ?? null,
      mentions: mentionedUserIds,
    })

    if (error) {
      showToast('Failed to send', 'error')
    } else {
      setNewMessage('')
      if (typingStartTimerRef.current) clearTimeout(typingStartTimerRef.current)
      if (typingStopTimerRef.current) clearTimeout(typingStopTimerRef.current)
      if (presenceChannelRef.current && staff?.id) void presenceChannelRef.current.track({ is_typing: false, typing_at: new Date().toISOString() })
      setReplyTo(null)
      setShowMentionPicker(false)
    }
  }

  const uploadMessageAttachment = async (file: File) => {
    if (!selectedChannel || !staff || uploadingAttachment) return
    const allowedTypes = new Set(['application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/vnd.ms-powerpoint','application/vnd.openxmlformats-officedocument.presentationml.presentation','text/plain','text/csv','image/jpeg','image/png','image/webp','image/gif','audio/mpeg','audio/mp4','audio/ogg','video/mp4','video/webm'])
    if (!allowedTypes.has(file.type)) { showToast('This file type is not allowed.', 'error'); return }
    if (file.size <= 0 || file.size > 20 * 1024 * 1024) { showToast('Choose a file smaller than 20 MB.', 'error'); return }
    if (selectedChannel.is_announcement && !replyTo && !canPublishAnnouncements) { showToast('Only owners, admins, and managers can publish announcements.', 'error'); return }
    setUploadingAttachment(true)
    const messageId = crypto.randomUUID()
    const objectId = crypto.randomUUID()
    const objectPath = selectedChannel.id + '/' + staff.id + '/' + objectId
    let uploadAttempted = false
    let messageCreated = false
    try {
      const messageResult = await supabase.from('messages').insert({ id: messageId, channel_id: selectedChannel.id, sender_id: staff.id, content: file.name, message_type: 'file', parent_id: replyTo?.id ?? null })
      if (messageResult.error) throw messageResult.error
      messageCreated = true
      uploadAttempted = true
      const uploadResult = await supabase.storage.from('message-attachments').upload(objectPath, file, { contentType: file.type, upsert: false })
      if (uploadResult.error) throw uploadResult.error
      const metadataResult = await supabase.from('message_attachments').insert({ id: objectId, business_id: staff.business_id, channel_id: selectedChannel.id, message_id: messageId, uploader_staff_id: staff.id, object_path: objectPath, file_name: file.name.slice(0,255), mime_type: file.type, size_bytes: file.size })
      if (metadataResult.error) throw metadataResult.error
      setNewMessage('');
      if (typingStartTimerRef.current) clearTimeout(typingStartTimerRef.current)
      if (typingStopTimerRef.current) clearTimeout(typingStopTimerRef.current)
      if (presenceChannelRef.current && staff.id) void presenceChannelRef.current.track({ is_typing: false, typing_at: new Date().toISOString() })
      setReplyTo(null); await loadMessages(selectedChannel.id); showToast('File attached to the conversation.', 'success')
    } catch (error) {
      console.error('Message attachment upload failed:', error)
      let canDeletePlaceholderMessage = true
      let recoveryNotified = false

      if (uploadAttempted) {
        const storageCleanup = await supabase.storage.from('message-attachments').remove([objectPath])
        if (storageCleanup.error) {
          // Preserve a durable, channel-scoped cleanup record when Storage
          // cannot remove the object. A null message_id makes it discoverable
          // by the channel cleanup retry action.
          const recoveryRecord = await supabase.from('message_attachments').insert({
            // The RLS policy binds the manifest ID to the final object-path UUID.
            // Reuse the upload's objectId so cleanup recovery remains authorized.
            id: objectId,
            business_id: staff.business_id,
            channel_id: selectedChannel.id,
            message_id: null,
            uploader_staff_id: staff.id,
            object_path: objectPath,
            file_name: file.name.slice(0, 255),
            mime_type: file.type,
            size_bytes: file.size,
          })
          if (recoveryRecord.error) {
            console.error('Attachment cleanup recovery record could not be saved:', recoveryRecord.error, { objectPath })
            canDeletePlaceholderMessage = false
            showToast('Upload failed. File cleanup also failed; a manager must review this channel.', 'error')
          } else {
            recoveryNotified = true
            showToast('Upload failed. File cleanup is pending; use Clean up files to retry.', 'error')
          }
        }
      }

      if (messageCreated && canDeletePlaceholderMessage) {
        const messageCleanup = await supabase.from('messages').delete().eq('id', messageId)
        if (messageCleanup.error) {
          console.error('Failed to remove the failed-upload message:', messageCleanup.error)
          showToast('Upload failed. The message could not be removed; please retry message deletion.', 'error')
          return
        }
      }

      if (canDeletePlaceholderMessage && !recoveryNotified) {
        showToast(error instanceof Error ? error.message : 'Could not upload this file.', 'error')
      }
    } finally { setUploadingAttachment(false); if (attachmentInputRef.current) attachmentInputRef.current.value = '' }
  }

  const openMessageAttachment = async (attachment: MessageAttachment) => {
    const result = await supabase.storage.from('message-attachments').createSignedUrl(attachment.object_path, 60)
    if (result.error || !result.data?.signedUrl) { showToast(result.error?.message || 'Could not open this attachment.', 'error'); return }
    window.open(result.data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  const createTaskFromMessage = async (messageId: string) => {
    try {
      const { data, error } = await supabase.rpc('create_task_from_message', {
        p_message_id: messageId,
      })
      if (error || !data) {
        showToast(error?.message || 'Could not create a task from this message.', 'error')
        return
      }
      showToast('Task created or already linked. Manage it in Tasks.', 'success')
    } catch (error) {
      console.error('Message-to-task conversion failed:', error)
      showToast('Could not create a task from this message.', 'error')
    }
  }

  const toggleMessagePin = async (messageId: string) => {
    if (!selectedChannel || !staff?.id || pinningMessageIds.includes(messageId)) return
    const existingPin = pinnedMessages.find((pin) => pin.message_id === messageId)
    if (existingPin && existingPin.pinned_by_staff_id !== staff.id && !canPublishAnnouncements) {
      showToast('Only the person who pinned this message or a channel manager can remove the pin.', 'error')
      return
    }
    setPinningMessageIds((previous) => [...previous, messageId])
    try {
      const result = existingPin
        ? await supabase.from('channel_message_pins').delete().eq('channel_id', selectedChannel.id).eq('message_id', messageId)
        : await supabase.from('channel_message_pins').insert({ business_id: staff.business_id, channel_id: selectedChannel.id, message_id: messageId, pinned_by_staff_id: staff.id })
      if (result.error) throw result.error
      setPinnedMessages((previous) => existingPin
        ? previous.filter((pin) => pin.message_id !== messageId)
        : [...previous, { message_id: messageId, pinned_by_staff_id: staff.id, content: messages.find((message) => message.id === messageId)?.content ?? 'Pinned message', created_at: messages.find((message) => message.id === messageId)?.created_at ?? new Date().toISOString() }])
      showToast(existingPin ? 'Message unpinned.' : 'Message pinned for this channel.', 'success')
    } catch (error) {
      console.error('Message pin update failed:', error)
      showToast('Could not update the message pin. Please try again.', 'error')
    } finally {
      setPinningMessageIds((previous) => previous.filter((id) => id !== messageId))
    }
  }

  const createChannel = async () => {
    if (!newChannelName.trim() || !staff?.business_id) return
    const { data, error } = await supabase
      .from('channels')
      .insert({ 
        name: newChannelName.toLowerCase().replace(/\s+/g, '-'), 
        type: 'public',
        is_announcement: newChannelType === 'announcement',
        business_id: staff.business_id,
        created_by: staff.id,
      })
      .select()
      .single()

    if (error) {
      showToast(error.message, 'error')
    } else {
      // Auto-join the new channel. The channel itself already exists, so a
      // failure here must not be reported as a clean success -- the creator
      // would have a channel they cannot see.
      const { error: joinError } = await supabase
        .from('channel_members')
        .upsert({
          channel_id: data.id,
          staff_id: staff.id,
          user_id: staff.user_id ?? null,
          role: 'owner',
        }, { onConflict: 'channel_id,staff_id', ignoreDuplicates: true })
      await loadChannels()
      setSelectedChannel({ ...data, unread_count: 0, last_message_at: null })
      setNewChannelName('')
      setNewChannelType('public')
      setCreatingChannel(false)
      if (joinError) {
        showToast(`#${data.name} was created, but you could not be added to it. Open it from the list to join.`, 'error')
        return
      }
      showToast(`#${data.name} created!`, 'success')
    }
  }

  const joinChannel = async (channelId: string) => {
    const { error } = await supabase.rpc('join_channel', { p_channel_id: channelId })
    if (error) {
      showToast('Could not join that channel. Please try again.', 'error')
      return
    }
    await loadChannels()
    const channel = channels.find((c) => c.id === channelId)
    if (channel) setSelectedChannel(channel)
  }

  const addReaction = async (messageId: string, emoji: string) => {
    const { error } = await supabase.from('message_reactions').insert({ message_id: messageId, staff_id: staff?.id, emoji })
    if (error) {
      showToast('Could not add that reaction. Please try again.', 'error')
      return
    }
    setShowEmojiPicker(null)
  }

  const deleteMessage = async (messageId: string) => {
    // Read the manifest first. Storage and Postgres do not share a transaction.
    const { data: attachments, error: attachmentReadError } = await supabase
      .from('message_attachments')
      .select('id,object_path')
      .eq('message_id', messageId)

    if (attachmentReadError) {
      showToast('Could not prepare attachment cleanup. The message was kept.', 'error')
      return
    }

    // Delete the message first. If RLS denies deletion, leave both the file
    // and metadata untouched. ON DELETE SET NULL turns the manifest into a
    // discoverable cleanup item after the message deletion succeeds.
    const { error: messageDeleteError } = await supabase
      .from('messages')
      .delete()
      .eq('id', messageId)

    if (messageDeleteError) {
      showToast('Could not delete the message. Its attachments were not changed.', 'error')
      return
    }

    setMessages((previous) => previous.filter((message) => message.id !== messageId))

    const objectPaths = (attachments ?? []).map((attachment) => attachment.object_path)
    if (objectPaths.length) {
      const { error: storageError } = await supabase
        .storage.from('message-attachments')
        .remove(objectPaths)

      if (storageError) {
        showToast('Message deleted. Attachment cleanup is pending; use Clean up files to retry.', 'error')
        return
      }
    }

    const attachmentIds = (attachments ?? []).map((attachment) => attachment.id)
    if (attachmentIds.length) {
      const { error: metadataDeleteError } = await supabase
        .from('message_attachments')
        .delete()
        .in('id', attachmentIds)

      if (metadataDeleteError) {
        console.error('Attachment metadata cleanup is pending:', metadataDeleteError)
        showToast('Message deleted. Attachment cleanup is pending; use Clean up files to retry.', 'error')
        return
      }
    }

    showToast('Message deleted', 'info')
  }

  const retryOrphanedAttachmentCleanup = async () => {
    if (!selectedChannel || !staff?.id || cleaningAttachments) return
    setCleaningAttachments(true)
    try {
      let query = supabase
        .from('message_attachments')
        .select('id,object_path,uploader_staff_id')
        .eq('channel_id', selectedChannel.id)
        .is('message_id', null)

      // Ordinary members can retry only their own orphaned uploads.
      // Channel moderators can retry cleanup for the whole channel.
      if (!canPublishAnnouncements) query = query.eq('uploader_staff_id', staff.id)

      const { data: orphaned, error: readError } = await query
      if (readError) throw readError
      if (!orphaned?.length) {
        showToast('No pending attachment cleanup was found.', 'info')
        return
      }

      const paths = orphaned.map((attachment) => attachment.object_path)
      const { error: storageError } = await supabase.storage.from('message-attachments').remove(paths)
      if (storageError) throw storageError

      const { error: metadataError } = await supabase
        .from('message_attachments')
        .delete()
        .in('id', orphaned.map((attachment) => attachment.id))
      if (metadataError) throw metadataError

      showToast('Pending attachment cleanup completed.', 'success')
    } catch (error) {
      console.error('Orphaned attachment cleanup failed:', error)
      showToast('Attachment cleanup is still pending. Please retry.', 'error')
    } finally {
      setCleaningAttachments(false)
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

  const messageMentionSuggestions = getMentionableMembers()
    .filter((member) => {
      const label = member.full_name || member.name
      return !mentionQuery || label.toLowerCase().includes(mentionQuery.toLowerCase())
    })
    .slice(0, 8)

  useEffect(() => {
    if (!focusedMessageId) return
    document.querySelector(`[data-message-id="${focusedMessageId}"]`)?.scrollIntoView({ behavior: 'smooth', block: 'center' })
  }, [messages, focusedMessageId])

  // Render root messages by date; replies stay attached to their parent.
  const repliesByParent = new Map<string, Message[]>()
  messages.filter((msg) => msg.parent_id).forEach((msg) => {
    const replies = repliesByParent.get(msg.parent_id!) ?? []
    replies.push(msg)
    repliesByParent.set(msg.parent_id!, replies)
  })
  const groupedMessages: { date: string; messages: Message[] }[] = []
  let lastDate = ''
  messages.filter((msg) => !msg.parent_id).forEach((msg) => {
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
                setFocusedMessageId(null)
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
          <button onClick={() => { setGroupName(''); setSelectedGroupMembers([]); setShowGroupPicker(true) }} className="flex items-center gap-2 text-xs text-[var(--av-text)] mb-3"><Users size={14}/> New group conversation</button>
          <button onClick={() => { setOrgChannelScope('team'); setOrgChannelTargetId(''); setShowOrgChannelPicker(true) }} className="flex items-center gap-2 text-xs text-[var(--av-text)] mb-3"><Users size={14}/> Team / department channel</button>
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
              <label className="flex items-center gap-2 text-xs text-[var(--av-text-secondary)]">
                <input
                  type="checkbox"
                  checked={newChannelType === 'announcement'}
                  disabled={!canPublishAnnouncements}
                  onChange={(event) => setNewChannelType(event.target.checked ? 'announcement' : 'public')}
                />
                Announcement channel
              </label>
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
          <div className="relative px-4 py-3 border-b border-[var(--av-border-strong)]/[0.06] bg-[var(--av-surface)] flex items-center gap-3">
            <button
              onClick={() => setSelectedChannel(null)}
              className="md:hidden p-1 hover:bg-black/[0.05] rounded"
            >
              <ArrowLeft size={20} />
            </button>
            <div className="flex items-center gap-2">
              <Hash size={18} className="text-[var(--av-text)]" />
              <span className="font-medium text-[var(--av-text)]">{selectedChannel.type === 'direct' ? (selectedChannel.description || 'Direct message') : selectedChannel.name}</span>
              <span className="text-[11px] text-[var(--av-text-secondary)]" aria-live="polite">{onlineClientCount} active</span>
              {typingClientCount > 0 && <span className="text-[11px] text-[var(--av-primary)]" aria-live="polite">Typing in {typingClientCount} other session{typingClientCount === 1 ? '' : 's'}…</span>}
            </div>
            <div className="ml-auto flex items-center gap-1">
              <button
                type="button"
                onClick={() => { setShowMessageSearch((open) => !open); setMessageSearchResults([]) }}
                className="p-2 rounded-lg hover:bg-[var(--av-surface-3)]"
                title="Search messages across accessible channels"
                aria-label="Search messages across accessible channels"
              ><Search size={17} /></button>
              <button type="button" onClick={() => setShowPinnedMessages((open) => !open)} className="rounded-lg px-2 py-2 text-xs text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-3)]" aria-expanded={showPinnedMessages} aria-label="Show pinned messages"><Pin size={15} className="inline mr-1" />{pinnedMessages.length} pinned</button>
              <button
                type="button"
                onClick={() => void retryOrphanedAttachmentCleanup()}
                disabled={cleaningAttachments}
                className="rounded-lg px-2 py-2 text-xs text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-3)] disabled:opacity-50"
                title="Retry cleanup for orphaned attachments in this channel"
                aria-label="Retry pending attachment cleanup"
              ><Trash2 size={15} className="inline mr-1" />{cleaningAttachments ? 'Cleaning…' : 'Clean up files'}</button>
              <button onClick={() => setShowDocumentPicker(true)} className="p-2 rounded-lg hover:bg-[var(--av-surface-3)]" title="Share document"><Paperclip size={17} /></button>
            </div>
            {showMessageSearch && (
              <div className="absolute right-3 top-full z-40 mt-2 w-[min(92vw,28rem)] rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 shadow-xl">
                <div className="flex items-center gap-2">
                  <input
                    autoFocus
                    value={messageSearchQuery}
                    onChange={(event) => setMessageSearchQuery(event.target.value)}
                    onKeyDown={(event) => { if (event.key === 'Enter') void searchMessages() }}
                    placeholder="Search messages across channels"
                    className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
                  />
                  <button type="button" onClick={() => void searchMessages()} disabled={!messageSearchQuery.trim() || searchingMessages} className="rounded-lg bg-[var(--av-primary)] px-3 py-2 text-sm text-white disabled:opacity-50">
                    {searchingMessages ? '…' : 'Search'}
                  </button>
                  <button type="button" onClick={() => setShowMessageSearch(false)} aria-label="Close message search" className="p-2 text-[var(--av-text-secondary)]"><X size={16}/></button>
                </div>
                <div className="mt-2 max-h-80 overflow-y-auto">
                  {searchingMessages ? (
                    <p className="p-3 text-xs text-[var(--av-text-secondary)]">Searching messages…</p>
                  ) : messageSearchResults.length === 0 ? (
                    messageSearchQuery.trim() ? <p className="p-3 text-xs text-[var(--av-text-secondary)]">No messages match this search.</p> : <p className="p-3 text-xs text-[var(--av-text-secondary)]">Search messages in the current channel.</p>
                  ) : messageSearchResults.map((result) => (
                    <button
                      key={result.id}
                      type="button"
                      onClick={() => {
                        const existingChannel = channels.find((channel) => channel.id === result.channel_id)
                        setSelectedChannel(existingChannel ?? ({
                          id: result.channel_id,
                          name: result.channel_name,
                          description: result.channel_description,
                          type: result.channel_type,
                          is_announcement: result.channel_is_announcement,
                          unread_count: 0,
                          last_message_at: result.created_at,
                        } as Channel))
                        setFocusedMessageId(result.id)
                        setShowMessageSearch(false)
                      }}
                      className="block w-full rounded-lg px-3 py-2 text-left hover:bg-[var(--av-surface-3)]"
                    >
                      <span className="block text-xs font-semibold text-[var(--av-text)]">#{result.channel_name} · {result.sender_name} · {formatTime(result.created_at)}</span>
                      <span className="mt-1 block text-sm text-[var(--av-text-secondary)] line-clamp-2">{result.content}</span>
                    </button>
                  ))}
                </div>
              </div>
            )}
            {showPinnedMessages && (
              <div className="absolute right-3 top-full z-40 mt-2 w-[min(92vw,28rem)] rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 shadow-xl">
                <div className="mb-2 flex items-center justify-between"><span className="text-sm font-semibold text-[var(--av-text)]">Pinned messages</span><button type="button" onClick={() => setShowPinnedMessages(false)} aria-label="Close pinned messages" className="p-1 text-[var(--av-text-secondary)]"><X size={15}/></button></div>
                {pinnedMessages.length === 0 ? <p className="p-3 text-xs text-[var(--av-text-secondary)]">No pinned messages in this channel.</p> : <div className="max-h-72 overflow-y-auto">{pinnedMessages.map((pin) => <button key={pin.message_id} type="button" onClick={() => { setFocusedMessageId(pin.message_id); setShowPinnedMessages(false) }} className="block w-full rounded-lg px-3 py-2 text-left hover:bg-[var(--av-surface-3)]"><span className="block text-xs text-[var(--av-text-secondary)]">{formatTime(pin.created_at)}</span><span className="mt-1 block text-sm text-[var(--av-text)] line-clamp-2">{pin.content}</span></button>)}</div>}
              </div>
            )}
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
                    <div key={msg.id} data-message-id={msg.id} className="group py-1">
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
                              {msg.sender_id === staff?.id && (
                                <button
                                  onClick={() => deleteMessage(msg.id)}
                                  className="opacity-0 group-hover:opacity-100 text-xs text-[var(--av-danger)] hover:text-[var(--av-danger)] transition"
                                >
                                  <Trash2 size={12} />
                                </button>
                              )}
                            </div>
                            {msg.message_type === 'announcement' && <span className="mb-1 inline-flex rounded-full bg-[var(--av-primary-soft)] px-2 py-0.5 text-[10px] font-semibold text-[var(--av-primary)]">Announcement</span>}
            <p className="text-sm text-[var(--av-text)] break-words">{msg.message_type === 'file' ? 'Attached file' : msg.content}</p>
                            {(msg.attachments ?? []).map((attachment) => (
                              <button key={attachment.id} type="button" onClick={() => void openMessageAttachment(attachment)} className="mt-2 flex max-w-full items-center gap-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-left hover:bg-[var(--av-surface-3)]">
                                <FileText size={16} className="shrink-0 text-[var(--av-primary)]" />
                                <span className="min-w-0"><span className="block truncate text-sm font-medium text-[var(--av-text)]">{attachment.file_name}</span><span className="text-xs text-[var(--av-text-secondary)]">{(attachment.size_bytes / 1024 / 1024).toFixed(2)} MB · Secure download</span></span><ExternalLink size={14} className="ml-auto shrink-0" />
                              </button>
                            ))}
                            <button
                              type="button"
                              onClick={() => setReplyTo(msg)}
                              className="mt-1 text-xs text-[var(--av-primary)] hover:underline"
                              aria-label={`Reply to ${msg.sender_name || 'message'}`}
                            >
                              Reply{(repliesByParent.get(msg.id)?.length ?? 0) > 0 ? ` · ${repliesByParent.get(msg.id)!.length} replies` : ''}
                            </button>
                            {msg.message_type !== 'system' && (
                              <button
                                type="button"
                                onClick={() => void createTaskFromMessage(msg.id)}
                                className="ml-3 mt-1 text-xs text-[var(--av-text-secondary)] hover:text-[var(--av-primary)]"
                              >Create task</button>
                            )}
                            {msg.message_type !== 'system' && (() => {
                              const pin = pinnedMessages.find((item) => item.message_id === msg.id)
                              const canUnpin = !pin || pin.pinned_by_staff_id === staff?.id || canPublishAnnouncements
                              return (
                                <button type="button" onClick={() => void toggleMessagePin(msg.id)} disabled={!canUnpin || pinningMessageIds.includes(msg.id)} className="ml-3 mt-1 inline-flex items-center gap-1 text-xs text-[var(--av-text-secondary)] hover:text-[var(--av-primary)] disabled:opacity-50" aria-label={pin ? 'Unpin message' : 'Pin message'} title={pin ? 'Pinned in this channel' : 'Pin for this channel'}><Pin size={12} />{pin ? 'Pinned' : 'Pin'}</button>
                              )
                            })()}
                            {(repliesByParent.get(msg.id) ?? []).map((reply) => (
                              <div key={reply.id} data-message-id={reply.id} className="mt-2 ml-3 border-l-2 border-[var(--av-border)] pl-3">
                                <div className="flex items-baseline gap-2">
                                  <span className="text-xs font-semibold text-[var(--av-text)]">{reply.sender_name}</span>
                                  <span className="text-[11px] text-[var(--av-text-secondary)]">{formatTime(reply.created_at)}</span>
                                </div>
                                <p className="text-sm text-[var(--av-text)] break-words">{reply.message_type === 'file' ? 'Attached file' : reply.content}</p>
                                {(reply.attachments ?? []).map((attachment) => (
                                  <button key={attachment.id} type="button" onClick={() => void openMessageAttachment(attachment)} className="mt-2 flex max-w-full items-center gap-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-left hover:bg-[var(--av-surface-3)]">
                                    <FileText size={15} className="shrink-0 text-[var(--av-primary)]" /><span className="min-w-0"><span className="block truncate text-xs font-medium text-[var(--av-text)]">{attachment.file_name}</span><span className="text-[11px] text-[var(--av-text-secondary)]">{(attachment.size_bytes / 1024 / 1024).toFixed(2)} MB · Secure download</span></span><ExternalLink size={13} className="ml-auto shrink-0" />
                                  </button>
                                ))}
                                <button
                                  type="button"
                                  onClick={() => void createTaskFromMessage(reply.id)}
                                  className="mt-1 text-xs text-[var(--av-text-secondary)] hover:text-[var(--av-primary)]"
                                >Create task</button>
                              </div>
                            ))}
                            {msg.shared_document_id && (
                              <button onClick={() => void openSharedDocument(msg.shared_document_id!)} className="mt-2 flex items-center gap-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-left hover:bg-[var(--av-surface-3)]">
                                <span className="w-9 h-9 rounded-lg bg-[var(--av-primary-soft)] text-[var(--av-primary)] flex items-center justify-center"><FileText size={16} /></span>
                                <span><span className="block text-sm font-medium">{documents.find(d => d.id === msg.shared_document_id)?.title || 'Shared document'}</span><span className="text-xs text-[var(--av-text-secondary)]">{msg.shared_document_access || 'view'} · Open document</span></span><ExternalLink size={14} className="ml-auto" />
                              </button>
                            )}
                            <div className="flex items-center gap-1 mt-1">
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
            {replyTo && (
              <div className="mb-2 flex items-center justify-between rounded-lg bg-[var(--av-surface-3)] px-3 py-2 text-xs">
                <span className="text-[var(--av-text-secondary)]">Replying to <strong className="text-[var(--av-text)]">{replyTo.sender_name || 'message'}</strong></span>
                <button type="button" onClick={() => setReplyTo(null)} className="text-[var(--av-text-secondary)] hover:text-[var(--av-text)]" aria-label="Cancel reply">Cancel</button>
              </div>
            )}
            <div className="flex items-end gap-3">
              <input ref={attachmentInputRef} type="file" className="hidden"
                accept=".pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.txt,.csv,.jpg,.jpeg,.png,.webp,.gif,.mp3,.m4a,.ogg,.mp4,.webm"
                onChange={(event) => { const file = event.target.files?.[0]; if (file) void uploadMessageAttachment(file) }} />
              <button type="button" onClick={() => attachmentInputRef.current?.click()} disabled={uploadingAttachment || Boolean(selectedChannel.is_announcement && !canPublishAnnouncements && !replyTo)}
                className="rounded-xl border border-[var(--av-border)] p-3 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-3)] disabled:opacity-50" aria-label="Attach a file" title="Attach a file"><Paperclip size={18} /></button>
              <div className="flex-1 relative">
                {showMentionPicker && messageMentionSuggestions.length > 0 && (
                  <div className="absolute bottom-full left-0 right-0 z-30 mb-2 max-h-64 overflow-y-auto rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-1 shadow-xl">
                    {messageMentionSuggestions.map((member, index) => (
                      <button
                        key={member.id}
                        type="button"
                        onMouseDown={(event) => event.preventDefault()}
                        onClick={() => insertMessageMention(member)}
                        className={`flex w-full items-center gap-2 rounded-lg px-3 py-2 text-left ${index === selectedMentionIndex ? 'bg-[var(--av-surface-3)]' : 'hover:bg-[var(--av-surface-3)]'}`}
                      >
                        <Avatar name={member.full_name || member.name || 'User'} src={member.avatar_url || undefined} size={28} />
                        <span className="min-w-0">
                          <span className="block truncate text-sm text-[var(--av-text)]">{member.full_name || member.name}</span>
                          <span className="block truncate text-xs text-[var(--av-text-secondary)]">{member.email || ''}</span>
                        </span>
                      </button>
                    ))}
                  </div>
                )}
                <textarea
                  ref={messageInputRef}
                  value={newMessage}
                  onChange={(e) => handleMessageChange(e.target.value, e.target.selectionStart)}
                  placeholder={replyTo ? `Reply to ${replyTo.sender_name || 'message'}` : selectedChannel.is_announcement && !canPublishAnnouncements ? 'Reply to an announcement thread' : `Message #${selectedChannel.name}`}
                  disabled={Boolean(selectedChannel.is_announcement && !canPublishAnnouncements && !replyTo)}
                  className="w-full resize-none rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text)] bg-[var(--av-surface)] placeholder:text-[var(--av-text)]/40 focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30 disabled:cursor-not-allowed disabled:opacity-60"
                  rows={1}
                  onKeyDown={(e) => {
                    if (showMentionPicker && messageMentionSuggestions.length > 0) {
                      if (e.key === 'ArrowDown') {
                        e.preventDefault()
                        setSelectedMentionIndex((index) => Math.min(index + 1, messageMentionSuggestions.length - 1))
                        return
                      }
                      if (e.key === 'ArrowUp') {
                        e.preventDefault()
                        setSelectedMentionIndex((index) => Math.max(index - 1, 0))
                        return
                      }
                      if (e.key === 'Enter') {
                        e.preventDefault()
                        insertMessageMention(messageMentionSuggestions[selectedMentionIndex])
                        return
                      }
                      if (e.key === 'Escape') {
                        e.preventDefault()
                        setShowMentionPicker(false)
                        return
                      }
                    }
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
                disabled={!newMessage.trim() || Boolean(selectedChannel.is_announcement && !canPublishAnnouncements && !replyTo)}
                className="p-3 rounded-xl avenize-gradient text-white disabled:opacity-50 disabled:cursor-not-allowed hover:opacity-90 transition"
              >
                <Send size={18} />
              </button>
            </div>
            <p className="text-xs text-[var(--av-text)] mt-2">{uploadingAttachment ? 'Uploading secure attachment…' : 'Press Enter to send, Shift+Enter for new line · Attachments up to 20 MB'}</p>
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
        <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4"><div className="w-full max-w-md bg-[var(--av-surface)] rounded-2xl p-5 shadow-2xl"><div className="flex items-center justify-between mb-4"><div><h3 className="font-semibold">New direct message</h3><p className="text-xs text-[var(--av-text-secondary)]">Choose a person in your business.</p></div><button onClick={() => setShowDirectPicker(false)}><X size={18}/></button></div><div className="space-y-1 max-h-80 overflow-y-auto">{teamMembers.filter(m => m.id !== staff?.id).map(m => <button key={m.id} onClick={() => void startDirectMessage(m.id)} className="w-full flex items-center gap-3 p-3 rounded-xl text-left hover:bg-[var(--av-surface-3)]"><Avatar name={m.full_name || m.name || 'User'} src={m.avatar_url || undefined} size={36} /><div><div className="text-sm font-medium">{m.full_name || m.name}</div><div className="text-xs text-[var(--av-text-secondary)]">{m.email || ''}</div></div></button>)}</div></div></div>
      )}

      {showOrgChannelPicker && (
        <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4">
          <div className="w-full max-w-md bg-[var(--av-surface)] rounded-2xl p-5 shadow-2xl">
            <div className="flex items-center justify-between mb-4">
              <div>
                <h3 className="font-semibold text-[var(--av-text)]">Organization channel</h3>
                <p className="text-xs text-[var(--av-text-secondary)]">Membership follows active organization assignments.</p>
              </div>
              <button type="button" onClick={() => setShowOrgChannelPicker(false)} aria-label="Close organization channel dialog"><X size={18}/></button>
            </div>
            <div className="flex gap-2 mb-4">
              <button type="button" onClick={() => { setOrgChannelScope('team'); setOrgChannelTargetId('') }} className={`flex-1 rounded-lg px-3 py-2 text-sm ${orgChannelScope === 'team' ? 'bg-[var(--av-primary-subtle)] text-[var(--av-text)]' : 'bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]'}`}>Team</button>
              <button type="button" onClick={() => { setOrgChannelScope('department'); setOrgChannelTargetId('') }} className={`flex-1 rounded-lg px-3 py-2 text-sm ${orgChannelScope === 'department' ? 'bg-[var(--av-primary-subtle)] text-[var(--av-text)]' : 'bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]'}`}>Department</button>
            </div>
            <label className="block text-xs font-medium text-[var(--av-text-secondary)] mb-1" htmlFor="avenize-org-channel-target">Choose {orgChannelScope}</label>
            <select id="avenize-org-channel-target" value={orgChannelTargetId} onChange={event => setOrgChannelTargetId(event.target.value)} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)] bg-[var(--av-surface)] mb-4">
              <option value="">Select {orgChannelScope}</option>
              {(orgChannelScope === 'team' ? orgTeams : orgDepartments).map(option => <option key={option.id} value={option.id}>{option.name}</option>)}
            </select>
            <button type="button" disabled={!orgChannelTargetId || creatingOrgChannel} onClick={() => void createOrgChannel()} className="w-full rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] py-2 text-sm font-medium disabled:opacity-50">
              {creatingOrgChannel ? 'Opening…' : 'Open channel'}
            </button>
          </div>
        </div>
      )}

      {showGroupPicker && (
        <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4">
          <div className="w-full max-w-md bg-[var(--av-surface)] rounded-2xl p-5 shadow-2xl">
            <div className="flex items-center justify-between mb-4">
              <div>
                <h3 className="font-semibold text-[var(--av-text)]">New group conversation</h3>
                <p className="text-xs text-[var(--av-text-secondary)]">Create a private channel for selected colleagues.</p>
              </div>
              <button type="button" onClick={() => setShowGroupPicker(false)} aria-label="Close group conversation dialog"><X size={18}/></button>
            </div>
            <label className="block text-xs font-medium text-[var(--av-text-secondary)] mb-1" htmlFor="avenize-group-name">Group name</label>
            <input
              id="avenize-group-name"
              value={groupName}
              onChange={(event) => setGroupName(event.target.value)}
              maxLength={60}
              placeholder="e.g. Project launch"
              className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)] bg-[var(--av-surface)] mb-4"
            />
            <p className="text-xs font-medium text-[var(--av-text-secondary)] mb-2">Add colleagues</p>
            <div className="space-y-1 max-h-64 overflow-y-auto">
              {teamMembers.filter(member => member.id !== staff?.id).map(member => (
                <label key={member.id} className="flex items-center gap-3 p-2 rounded-lg hover:bg-[var(--av-surface-3)] cursor-pointer">
                  <input
                    type="checkbox"
                    checked={selectedGroupMembers.includes(member.id)}
                    onChange={() => setSelectedGroupMembers(previous => previous.includes(member.id)
                      ? previous.filter(id => id !== member.id)
                      : [...previous, member.id])}
                  />
                  <Avatar name={member.full_name || member.name || 'User'} src={member.avatar_url || undefined} size={32} />
                  <span className="min-w-0">
                    <span className="block text-sm text-[var(--av-text)]">{member.full_name || member.name}</span>
                    <span className="block text-xs text-[var(--av-text-secondary)]">{member.email || ''}</span>
                  </span>
                </label>
              ))}
              {teamMembers.filter(member => member.id !== staff?.id).length === 0 && (
                <p className="py-5 text-center text-sm text-[var(--av-text-secondary)]">No other active colleagues are available.</p>
              )}
            </div>
            <div className="flex justify-end gap-2 mt-4">
              <button type="button" onClick={() => setShowGroupPicker(false)} className="px-3 py-2 rounded-lg text-sm text-[var(--av-text-secondary)]">Cancel</button>
              <button
                type="button"
                onClick={() => void createGroupConversation()}
                disabled={!groupName.trim() || selectedGroupMembers.length === 0 || creatingGroup}
                className="px-4 py-2 rounded-lg text-sm font-medium bg-[var(--av-primary)] text-white disabled:opacity-50"
              >
                {creatingGroup ? 'Creating…' : 'Create private group'}
              </button>
            </div>
          </div>
        </div>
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
