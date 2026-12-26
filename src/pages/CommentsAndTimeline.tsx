import { formatDateTime } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  MessageSquare, Clock, User, Send, MoreHorizontal,
  Trash2, Edit2, Smile, Paperclip, AtSign,
  CheckCircle, UserPlus, Bell
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { Avatar } from '../components/ImageComponents'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'

interface Comment {
  id: string
  content: string
  content_html?: string
  entity_type: string
  entity_id: string
  user_id: string
  user_name?: string
  user_avatar?: string
  parent_id?: string
  depth: number
  reactions: Record<string, string[]>
  mentions?: string[]
  is_edited: boolean
  created_at: string
  replies?: Comment[]
  attachments?: Array<{ id: string; filename: string; storage_path: string; mime_type: string; file_size: number }>
}

interface TimelineItem {
  id: string
  entity_type: string
  entity_id: string
  activity_type: string
  title: string
  description?: string
  user_id: string
  user_name?: string
  content?: string
  created_at: string
}

interface MentionSuggestion {
  user_id: string
  user_name: string
  user_email: string
}

// Map full_name to user_name for compatibility

interface ActivityTimelineProps {
  entityType: string
  entityId: string
  title?: string
}

export default function ActivityTimeline({ entityType, entityId, title }: ActivityTimelineProps) {
  
  const { staff } = useAuth()
  const [timeline, setTimeline] = useState<TimelineItem[]>([])
  const [comments, setComments] = useState<Comment[]>([])
  const [newComment, setNewComment] = useState('')
  const [replyingTo, setReplyingTo] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [selectedFiles, setSelectedFiles] = useState<File[]>([])
  const [uploadingFiles, setUploadingFiles] = useState(false)
  
  // @mention autocomplete
  const [mentionSuggestions, setMentionSuggestions] = useState<MentionSuggestion[]>([])
  const [showMentionPopup, setShowMentionPopup] = useState(false)
  const [mentionSearch, setMentionSearch] = useState('')
  const [mentionStartIndex, setMentionStartIndex] = useState(-1)
  const [selectedMentionIndex, setSelectedMentionIndex] = useState(0)
  const [showEmojiPicker, setShowEmojiPicker] = useState(false)
  const [openCommentMenu, setOpenCommentMenu] = useState<string | null>(null)
  const textareaRef = useRef<HTMLTextAreaElement>(null)

  useEffect(() => {
    if (entityType && entityId) {
      loadData()
    }
  }, [entityType, entityId, staff?.business_id])

  // Fetch mention suggestions
  useEffect(() => {
    const fetchMentions = async () => {
      if (!mentionSearch) {
        // Load all team members when @ is typed
        if (staff?.business_id) {
          const { data } = await supabase
            .from('staff')
            .select('user_id, full_name, email')
            .eq('business_id', staff.business_id)
            .neq('user_id', staff.user_id)
            .limit(10)
          
          const mapped: MentionSuggestion[] = (data || []).map((row: any) => ({
            user_id: row.user_id,
            user_name: row.full_name,
            user_email: row.email,
          }))
          setMentionSuggestions(mapped)
        }
      } else {
        // Filter by search
        if (staff?.business_id) {
          const { data } = await supabase
            .from('staff')
            .select('user_id, full_name, email')
            .eq('business_id', staff.business_id)
            .neq('user_id', staff.user_id)
            .ilike('full_name', `${mentionSearch}%`)
            .limit(10)
          
          const mapped: MentionSuggestion[] = (data || []).map((row: any) => ({
            user_id: row.user_id,
            user_name: row.full_name,
            user_email: row.email,
          }))
          setMentionSuggestions(mapped)
        }
      }
    }
    
    if (showMentionPopup) {
      fetchMentions()
    }
  }, [mentionSearch, showMentionPopup, staff?.business_id, staff?.user_id])

  // Handle @ mention in text
  const handleCommentChange = (e: React.ChangeEvent<HTMLTextAreaElement>) => {
    const value = e.target.value
    const cursorPos = e.target.selectionStart
    const textBeforeCursor = value.slice(0, cursorPos)
    
    // Check if we're typing a mention
    const atIndex = textBeforeCursor.lastIndexOf('@')
    
    if (atIndex !== -1 && atIndex < cursorPos) {
      const textAfterAt = textBeforeCursor.slice(atIndex + 1)
      // Only show popup if there's no space after @
      if (!textAfterAt.includes(' ')) {
        setMentionStartIndex(atIndex)
        setMentionSearch(textAfterAt)
        setShowMentionPopup(true)
        setSelectedMentionIndex(0)
      } else {
        setShowMentionPopup(false)
      }
    } else {
      setShowMentionPopup(false)
    }
    
    setNewComment(value)
  }

  // Insert mention into text
  const insertMention = (user: MentionSuggestion) => {
    const before = newComment.slice(0, mentionStartIndex)
    const after = newComment.slice(textareaRef.current?.selectionStart || mentionStartIndex)
    const mentionText = `@${user.user_name} `
    
    setNewComment(before + mentionText + after)
    setShowMentionPopup(false)
    
    // Focus back on textarea
    setTimeout(() => {
      if (textareaRef.current) {
        const newPos = mentionStartIndex + mentionText.length
        textareaRef.current.focus()
        textareaRef.current.setSelectionRange(newPos, newPos)
      }
    }, 0)
  }

  /**
   * Open the mention popup from the toolbar. Mirrors typing "@" at the caret so
   * the keyboard flow and the button flow produce the same state.
   */
  const insertMentionTrigger = () => {
    const el = textareaRef.current
    const caret = el?.selectionStart ?? newComment.length
    setMentionStartIndex(caret)
    setMentionSearch('')
    setSelectedMentionIndex(0)
    setShowMentionPopup(true)
    el?.focus()
  }

  const insertEmoji = (emoji: string) => {
    const el = textareaRef.current
    const caret = el?.selectionStart ?? newComment.length
    const next = newComment.slice(0, caret) + emoji + newComment.slice(caret)
    setNewComment(next)
    setShowEmojiPicker(false)
    // Restore the caret after the inserted emoji.
    setTimeout(() => {
      if (el) {
        const pos = caret + emoji.length
        el.focus()
        el.setSelectionRange(pos, pos)
      }
    }, 0)
  }

  const { showToast } = useToast()

  const isOwnComment = (comment: Comment) => !!staff?.user_id && comment.user_id === staff.user_id

  const editComment = async (comment: Comment) => {
    const next = window.prompt('Edit comment', comment.content)
    if (next === null) return
    const content = next.trim()
    if (!content || content === comment.content) return
    if (!staff?.business_id || !staff.user_id || !isOwnComment(comment)) return
    const { error } = await supabase
      .from('comments')
      .update({ content, is_edited: true })
      .eq('id', comment.id)
      .eq('business_id', staff.business_id)
      .eq('user_id', staff.user_id)
    if (error) {
      console.error('Comment edit failed:', error)
      showToast('Could not update the comment. Please try again.', 'error')
      return
    }
    await loadData()
  }

  const deleteComment = async (comment: Comment) => {
    if (!staff?.business_id || !staff.user_id || !isOwnComment(comment)) return
    if (!window.confirm('Delete this comment? Replies to it are removed as well.')) return
    const { error } = await supabase.from('comments').delete()
      .eq('id', comment.id)
      .eq('business_id', staff.business_id)
      .eq('user_id', staff.user_id)
    if (error) {
      console.error('Comment delete failed:', error)
      showToast('Could not delete the comment. Please try again.', 'error')
      return
    }
    await loadData()
  }

  // Handle keyboard in mention popup
  const handleTextareaKeyDown = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if (showMentionPopup && mentionSuggestions.length > 0) {
      switch (e.key) {
        case 'ArrowDown':
          e.preventDefault()
          setSelectedMentionIndex(prev => Math.min(prev + 1, mentionSuggestions.length - 1))
          break
        case 'ArrowUp':
          e.preventDefault()
          setSelectedMentionIndex(prev => Math.max(prev - 1, 0))
          break
        case 'Enter':
        case 'Tab':
          e.preventDefault()
          insertMention(mentionSuggestions[selectedMentionIndex])
          break
        case 'Escape':
          setShowMentionPopup(false)
          break
      }
    }
  }

  async function loadData() {
    setLoading(true)
    if (!staff?.business_id) {
      setComments([])
      setTimeline([])
      setLoading(false)
      return
    }
    try {
      // Load comments
      const { data: commentsData } = await supabase
        .from('comments')
        .select('*')
        .eq('entity_type', entityType)
        .eq('entity_id', entityId)
        .eq('business_id', staff.business_id)
        .is('parent_id', null)
        .order('created_at', { ascending: true })

      // Load timeline
      const { data: timelineData } = await supabase
        .from('activity_timeline')
        .select('*')
        .eq('entity_type', entityType)
        .eq('entity_id', entityId)
        .eq('business_id', staff.business_id)
        .order('created_at', { ascending: false })

      const rootComments = (commentsData || []) as Comment[]
      const commentIds = rootComments.map(comment => comment.id)
      let attachments: Array<{ id: string; comment_id: string; file_id: string; filename: string; storage_path: string; mime_type: string; file_size: number }> = []
      if (commentIds.length) {
        const { data: attachmentRows } = await supabase
          .from('comment_attachments')
          .select('id, comment_id, file:file_id(id, filename, storage_path, mime_type, file_size)')
          .in('comment_id', commentIds)
          .eq('business_id', staff.business_id)
        attachments = (attachmentRows || []).flatMap((row: any) => row.file ? [{
          id: row.id, comment_id: row.comment_id, file_id: row.file.id,
          filename: row.file.filename, storage_path: row.file.storage_path,
          mime_type: row.file.mime_type, file_size: row.file.file_size,
        }] : [])
      }
      const byComment = new Map<string, Comment['attachments']>()
      for (const attachment of attachments) {
        const list = byComment.get(attachment.comment_id) || []
        list.push(attachment)
        byComment.set(attachment.comment_id, list)
      }
      setComments(rootComments.map(comment => ({ ...comment, attachments: byComment.get(comment.id) || [] })))
      setTimeline(timelineData || [])
    } catch (e) {
      console.error('Failed to load timeline:', e)
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmitComment() {
    if ((!newComment.trim() && selectedFiles.length === 0) || !staff?.business_id || !staff.user_id) return

    try {
      // Extract mentions from content
      const mentionMatches = newComment.match(/@(\w+(?:\s\w+)?)/g) || []
      const mentionedNames = mentionMatches.map(m => m.slice(1).trim())
      
      // Get user IDs for mentions
      let mentionedUserIds: string[] = []
      if (mentionedNames.length > 0) {
        const { data: mentionedUsers } = await supabase
          .from('staff')
          .select('user_id, full_name')
          .eq('business_id', staff.business_id)
          .in('full_name', mentionedNames)
        
        mentionedUserIds = mentionedUsers?.map(u => u.user_id) || []
      }

      const { data, error } = await supabase
        .from('comments')
        .insert({
          business_id: staff.business_id,
          user_id: staff.user_id,
          content: newComment,
          entity_type: entityType,
          entity_id: entityId,
          parent_id: replyingTo,
          depth: replyingTo ? 1 : 0,
          mentions: mentionedUserIds,
        })
        .select()
        .single()

      if (error) throw error

      const createdComment = data as Comment
      // The comment itself is already persisted at this point, so an attachment
      // failure must not be swallowed: the user would see no error and no
      // success, keep their text, and post a duplicate on the next click. Report
      // what happened, clear the composer, and tell them the comment survived.
      let attachmentFailure: string | null = null
      if (selectedFiles.length) {
        setUploadingFiles(true)
        for (const file of selectedFiles) {
          if (file.size > 10 * 1024 * 1024) {
            attachmentFailure = `${file.name} is larger than the 10 MB comment attachment limit.`
            continue
          }
          const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, '_')
          const storagePath = `${staff.business_id}/comments/${createdComment.id}/${crypto.randomUUID()}-${safeName}`
          try {
            const { error: uploadError } = await supabase.storage.from('files').upload(storagePath, file, {
              contentType: file.type || 'application/octet-stream', upsert: false,
            })
            if (uploadError) throw uploadError
            const { data: fileRow, error: fileError } = await supabase.from('file_attachments').insert({
              business_id: staff.business_id, uploader_id: staff.id, filename: file.name,
              original_filename: file.name, file_size: file.size, mime_type: file.type || 'application/octet-stream',
              storage_path: storagePath, storage_bucket: 'files',
              category: file.type.startsWith('image/') ? 'image' : 'general', access_level: 'business',
            }).select('id').single()
            if (fileError) throw fileError
            const { error: linkError } = await supabase.from('comment_attachments').insert({
              business_id: staff.business_id, comment_id: createdComment.id, file_id: fileRow.id, created_by: staff.id,
            })
            if (linkError) throw linkError
          } catch (attachmentError) {
            // Keep the already-uploaded object from becoming an orphan when the
            // database link fails after the storage write succeeded.
            const { error: cleanupError } = await supabase.storage.from('files').remove([storagePath])
            if (cleanupError) console.error('Rollback failed — an orphaned upload remains:', cleanupError)
            attachmentFailure = `${file.name} could not be attached.`
          }
        }
      }

      // Also add to timeline
      await supabase.from('activity_timeline').insert({
        business_id: staff.business_id,
        entity_type: entityType,
        entity_id: entityId,
        activity_type: mentionedUserIds.length > 0 ? 'mentioned' : 'commented',
        title: mentionedUserIds.length > 0 ? 'Mentioned someone' : 'Comment added',
        content: newComment.slice(0, 100),
        user_id: staff.user_id,
        user_name: staff.full_name,
      })

      setNewComment('')
      setSelectedFiles([])
      setReplyingTo(null)
      setShowMentionPopup(false)
      setUploadingFiles(false)
      loadData()
      if (attachmentFailure) {
        showToast(`Comment posted, but ${attachmentFailure} You can attach it by editing the comment.`, 'error')
      }
    } catch (e) {
      console.error('Failed to add comment:', e)
      setUploadingFiles(false)
      showToast('Your comment could not be posted. Nothing was saved — please try again.', 'error')
    }
  }

  async function openAttachment(storagePath: string) {
    const { data, error } = await supabase.storage.from('files').createSignedUrl(storagePath, 60 * 60)
    if (error || !data?.signedUrl) return
    window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  async function handleReaction(commentId: string, emoji: string) {
    if (!staff) return

    try {
      const comment = comments.find(c => c.id === commentId)
      if (!comment || !staff?.user_id) return

      const currentReactions = comment.reactions || {}
      const emojiReactions = currentReactions[emoji] || []
      
      if (emojiReactions.includes(staff.user_id)) {
        // Remove reaction
        const updated = emojiReactions.filter(id => id !== staff.user_id)
        const { error } = await supabase.from('comments').update({
          reactions: { ...currentReactions, [emoji]: updated }
        }).eq('id', commentId).eq('business_id', staff.business_id)
        if (error) throw error
      } else {
        // Add reaction
        const { error } = await supabase.from('comments').update({
          reactions: { ...currentReactions, [emoji]: [...emojiReactions, staff.user_id] }
        }).eq('id', commentId).eq('business_id', staff.business_id)
        if (error) throw error
      }

      loadData()
    } catch (e) {
      console.error('Failed to react:', e)
      showToast('That reaction could not be saved — please try again.', 'error')
    }
  }

  const activityIcons: Record<string, any> = {
    created: UserPlus,
    updated: Edit2,
    deleted: Trash2,
    completed: CheckCircle,
    assigned: User,
    commented: MessageSquare,
    mentioned: AtSign,
    status_changed: Bell,
  }

  // Merge timeline and comments
  const allItems = [
    ...timeline.map(t => ({ ...t, type: 'timeline' as const })),
    ...comments.map(c => ({ ...c, type: 'comment' as const })),
  ].sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime())

  return (
    <div className="space-y-6">
      {/* Header */}
      {title && (
        <div className="flex items-center justify-between">
          <h3 className="font-semibold">{title}</h3>
          <span className="text-sm text-black">{allItems.length} activities</span>
        </div>
      )}

      {/* Comment Input */}
      <div className="bg-white rounded-xl border border-black/[0.06] p-4 relative">
        <div className="flex gap-3">
          <Avatar name={staff?.full_name || staff?.name || 'User'} src={staff?.avatar_url} size={40} className="shrink-0" />
          <div className="flex-1">
            <div className="relative">
              <textarea
                ref={textareaRef}
                value={newComment}
                onChange={handleCommentChange}
                onKeyDown={handleTextareaKeyDown}
                placeholder={replyingTo ? 'Write a reply... Use @ to mention someone' : 'Add a comment... Use @ to mention someone'}
                className="w-full p-3 rounded-lg border border-black/10 resize-none text-sm focus:outline-none focus:border-[var(--av-primary, #4285F4)]"
                rows={3}
              />
              
              {/* @Mention Autocomplete Popup */}
              {showMentionPopup && mentionSuggestions.length > 0 && (
                <div className="absolute left-0 right-0 bottom-full mb-1 bg-white rounded-lg shadow-xl z-20 max-h-48 overflow-auto">
                  <div className="p-2">
                    <div className="text-xs text-black px-2 py-1 flex items-center gap-1">
                      <AtSign size={10} />
                      Mention someone
                    </div>
                    {mentionSuggestions.map((user, idx) => (
                      <button
                        key={user.user_id}
                        onClick={() => insertMention(user)}
                        className={`w-full flex items-center gap-2 px-2 py-2 rounded-lg text-left transition ${
                          selectedMentionIndex === idx 
                            ? 'bg-[var(--av-primary, #4285F4)]/10 text-[var(--av-primary, #4285F4)]' 
                            : 'hover:bg-black/10'
                        }`}
                      >
                        <div className="w-6 h-6 rounded-full bg-[var(--av-primary)] flex items-center justify-center text-white text-xs">
                          {user.user_name?.charAt(0) || '?'}
                        </div>
                        <div>
                          <div className="text-sm font-medium">{user.user_name}</div>
                          <div className="text-xs text-black">{user.user_email}</div>
                        </div>
                      </button>
                    ))}
                  </div>
                </div>
              )}
            </div>
            
            <div className="flex items-center justify-between mt-2">
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => insertMentionTrigger()}
                  aria-label="Mention someone"
                  className="p-1.5 rounded hover:bg-black/10 text-[var(--av-primary, #4285F4)]"
                  title="Mention someone"
                >
                  <AtSign size={16} />
                </button>
                <label className="p-1.5 rounded hover:bg-black/10 text-black cursor-pointer" title="Attach files">
                  <Paperclip size={16} />
                  <input type="file" multiple className="hidden" onChange={e => setSelectedFiles(Array.from(e.target.files || []))} />
                </label>
                <button
                  type="button"
                  onClick={() => setShowEmojiPicker(v => !v)}
                  aria-label="Insert emoji"
                  aria-expanded={showEmojiPicker}
                  className="p-1.5 rounded hover:bg-black/10 text-black"
                  title="Insert emoji"
                >
                  <Smile size={16} />
                </button>
              </div>
              {showEmojiPicker && (
                <div className="mt-2 flex flex-wrap gap-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-2" role="group" aria-label="Insert emoji">
                  {['👍', '🎉', '✅', '👀', '🙏', '🔥', '💡', '❓'].map(emoji => (
                    <button
                      key={emoji}
                      type="button"
                      onClick={() => insertEmoji(emoji)}
                      aria-label={`Insert ${emoji}`}
                      className="rounded px-2 py-1 text-lg hover:bg-black/5"
                    >
                      {emoji}
                    </button>
                  ))}
                </div>
              )}
              <button
                onClick={handleSubmitComment}
                disabled={(!newComment.trim() && selectedFiles.length === 0) || uploadingFiles}
                className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm disabled:opacity-50"
              >
                <Send size={14} />
                {uploadingFiles ? 'Uploading…' : replyingTo ? 'Reply' : 'Comment'}
              </button>
            </div>
          </div>
        </div>
      </div>

      {/* Timeline */}
      {loading ? (
        <div className="text-center py-8 text-black">Loading...</div>
      ) : allItems.length === 0 ? (
        <div className="text-center py-8 text-black">
          <MessageSquare size={32} className="mx-auto mb-2" />
          <p>No activity yet</p>
        </div>
      ) : (
        <div className="space-y-4">
          {allItems.map((item, _index) => {
            const isComment = item.type === 'comment'
            const commentItem = item as Comment & { type: 'comment' }
            const timelineItem = item as TimelineItem & { type: 'timeline' }

            if (isComment) {
              
              return (
                <div key={item.id} className="flex gap-3">
                  <div className="w-10 h-10 rounded-full from-emerald-500 to-teal-500 flex items-center justify-center text-white text-sm font-medium shrink-0">
                    {commentItem.user_name?.charAt(0) || 'U'}
                  </div>
                  <div className="flex-1">
                    <div className="bg-white rounded-xl border border-black/[0.06] p-4">
                      <div className="flex items-center justify-between mb-2">
                        <div className="flex items-center gap-2">
                          <span className="font-medium text-sm">{commentItem.user_name}</span>
                          {commentItem.is_edited && (
                            <span className="text-xs text-black">(edited)</span>
                          )}
                        </div>
                        <div className="flex items-center gap-2">
                          <span className="text-xs text-black">
                            {formatDateTime(new Date(commentItem.created_at))}
                          </span>
                          {isOwnComment(commentItem) && (
                            <div className="relative">
                              <button
                                type="button"
                                onClick={() => setOpenCommentMenu(openCommentMenu === commentItem.id ? null : commentItem.id)}
                                aria-haspopup="menu"
                                aria-expanded={openCommentMenu === commentItem.id}
                                aria-label="Comment actions"
                                className="p-1 rounded hover:bg-black/10"
                              >
                                <MoreHorizontal size={14} className="text-black" />
                              </button>
                              {openCommentMenu === commentItem.id && (
                                <div role="menu" className="absolute right-0 z-20 mt-1 min-w-[8rem] rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-elevated)] py-1 shadow-lg">
                                  <button
                                    type="button"
                                    role="menuitem"
                                    onClick={() => { setOpenCommentMenu(null); void editComment(commentItem) }}
                                    className="block w-full px-3 py-1.5 text-left text-sm text-[var(--av-text)] hover:bg-[var(--av-surface)]"
                                  >
                                    Edit
                                  </button>
                                  <button
                                    type="button"
                                    role="menuitem"
                                    onClick={() => { setOpenCommentMenu(null); void deleteComment(commentItem) }}
                                    className="block w-full px-3 py-1.5 text-left text-sm text-[var(--av-danger)] hover:bg-[var(--av-surface)]"
                                  >
                                    Delete
                                  </button>
                                </div>
                              )}
                            </div>
                          )}
                        </div>
                      </div>
                      {commentItem.content && <p className="text-sm whitespace-pre-wrap">{commentItem.content}</p>}
                      {!!commentItem.attachments?.length && (
                        <div className="flex flex-wrap gap-2 mt-3">
                          {commentItem.attachments.map(file => (
                            <button key={file.id} type="button" onClick={() => void openAttachment(file.storage_path)}
                              className="inline-flex items-center gap-2 px-3 py-1.5 rounded-lg border text-xs hover:bg-black/5">
                              <Paperclip size={12} /><span className="max-w-48 truncate">{file.filename}</span>
                            </button>
                          ))}
                        </div>
                      )}
                      
                      {/* Reactions */}
                      <div className="flex items-center gap-2 mt-3">
                        {Object.entries(commentItem.reactions || {}).map(([emoji, users]) => (
                          <button
                            key={emoji}
                            onClick={() => handleReaction(commentItem.id, emoji)}
                            className={`flex items-center gap-1 px-2 py-0.5 rounded-full text-sm ${
                              users.includes(staff?.user_id || '') 
                                ? 'bg-[var(--av-primary, #4285F4)]/10 text-[var(--av-primary, #4285F4)]' 
                                : 'bg-black/10 text-black/60'
                            }`}
                          >
                            {emoji} {users.length}
                          </button>
                        ))}
                        <button
                          onClick={() => setReplyingTo(commentItem.id)}
                          className="px-2 py-0.5 rounded-full text-sm text-black hover:bg-black/10"
                        >
                          Reply
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              )
            } else {
              const Icon = activityIcons[timelineItem.activity_type] || Clock
              return (
                <div key={item.id} className="flex gap-3">
                  <div className="w-10 h-10 rounded-full bg-black/10 flex items-center justify-center shrink-0">
                    <Icon size={16} className="text-black" />
                  </div>
                  <div className="flex-1 py-1">
                    <div className="flex items-center gap-2 text-sm">
                      <span className="font-medium">{timelineItem.user_name || 'System'}</span>
                      <span className="text-black">{timelineItem.title}</span>
                    </div>
                    {timelineItem.description && (
                      <p className="text-sm text-black mt-1">{timelineItem.description}</p>
                    )}
                    <span className="text-xs text-black mt-1 block">
                      {formatDateTime(new Date(timelineItem.created_at))}
                    </span>
                  </div>
                </div>
              )
            }
          })}
        </div>
      )}
    </div>
  )
}

// ============================================
// Dedicated Comments Page
// ============================================

export function CommentsPage() {
  const { staff } = useAuth()
  const [comments, setComments] = useState<Comment[]>([])
  const [loading, setLoading] = useState(true)
  const [filter, setFilter] = useState<'all' | 'mentions' | 'own'>('all')

  useEffect(() => {
    loadComments()
  }, [staff?.business_id, filter])

  async function loadComments() {
    if (!staff?.business_id) return
    setLoading(true)

    try {
      let query = supabase
        .from('comments')
        .select('*')
        .eq('business_id', staff.business_id)
        .order('created_at', { ascending: false })
        .limit(50)

      if (filter === 'mentions') {
        query = query.contains('mentions', [staff.user_id])
      } else if (filter === 'own') {
        query = query.eq('user_id', staff.user_id)
      }

      const { data } = await query
      setComments(data || [])
    } catch (e) {
      console.error('Failed to load comments:', e)
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="max-w-4xl mx-auto pb-20">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold">Comments</h1>
          <p className="text-sm text-black">All your mentions and comments</p>
        </div>
        <div className="flex gap-2">
          {(['all', 'mentions', 'own'] as const).map(f => (
            <button
              key={f}
              onClick={() => setFilter(f)}
              className={`px-3 py-1.5 rounded-lg text-sm ${
                filter === f 
                  ? 'bg-[var(--av-primary, #4285F4)] text-white' 
                  : 'bg-black/10 text-black/60'
              }`}
            >
              {f.charAt(0).toUpperCase() + f.slice(1)}
            </button>
          ))}
        </div>
      </div>

      {loading ? (
        <div className="text-center py-20 text-black">Loading...</div>
      ) : comments.length === 0 ? (
        <div className="text-center py-20 text-black">
          <MessageSquare size={48} className="mx-auto mb-4" />
          <p>No comments found</p>
        </div>
      ) : (
        <div className="space-y-4">
          {comments.map(comment => (
            <div key={comment.id} className="bg-white rounded-xl border border-black/[0.06] p-4">
              <div className="flex items-start gap-3">
                <div className="w-10 h-10 rounded-full to-pink-500 flex items-center justify-center text-white text-sm font-medium shrink-0">
                  {comment.user_name?.charAt(0) || 'U'}
                </div>
                <div className="flex-1">
                  <div className="flex items-center justify-between mb-2">
                    <div>
                      <span className="font-medium">{comment.user_name}</span>
                      <span className="text-xs px-2 py-0.5 rounded bg-black/10 text-black ml-2 uppercase">
                        {comment.entity_type}
                      </span>
                    </div>
                    <span className="text-xs text-black">
                      {formatDateTime(new Date(comment.created_at))}
                    </span>
                  </div>
                  <p className="text-sm">{comment.content}</p>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
