import { formatDate as formatDateLocale } from '../lib/format'
import { useCallback, useState, useEffect } from 'react'
import { 
  Folder, File, FileText, Image, FileSpreadsheet, Upload,
  Download, Search, MoreVertical, Eye, FolderPlus, Grid, List, Star, Pencil, Trash2
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { supabase } from '../lib/supabase'
import AvenizeState from '../components/AvenizeState'
import { DOCUMENT_UPLOAD_ACCEPT, validateDocumentUpload } from '../lib/documentUploadPolicy'
import { AvenizeActionFooter } from '../components/ui'
import Modal from '../components/Modal'
import EmptyState from '../components/EmptyState'

interface Document {
  id: string
  name: string
  type: string
  size: number
  folder_id: string | null
  url: string
  mime_type: string
  is_starred: boolean
  created_at: string
  updated_at: string
}

interface FolderItem {
  id: string
  name: string
  parent_id: string | null
  created_at: string
}

const FILE_ICONS: Record<string, React.ElementType> = {
  'folder': Folder,
  'pdf': FileText,
  'doc': FileText,
  'docx': FileText,
  'xls': FileSpreadsheet,
  'xlsx': FileSpreadsheet,
  'csv': FileSpreadsheet,
  'png': Image,
  'jpg': Image,
  'jpeg': Image,
  'gif': Image,
  'default': File,
}

/**
 * Row overflow menu. Kept as a local primitive because the grid and the list
 * both need the same two actions and Avenize has no shared menu component.
 */
function RowMenu({ items, align = 'right' }: {
  items: Array<{ label: string; icon: React.ElementType; onSelect: () => void; danger?: boolean }>
  align?: 'left' | 'right'
}) {
  const [open, setOpen] = useState(false)
  useEffect(() => {
    if (!open) return
    const close = () => setOpen(false)
    window.addEventListener('click', close)
    return () => window.removeEventListener('click', close)
  }, [open])

  return (
    <div className="relative" onClick={(e) => e.stopPropagation()}>
      <button
        type="button"
        onClick={() => setOpen(o => !o)}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-label="More actions"
        className="p-1 rounded-lg hover:bg-black/5 transition"
      >
        <MoreVertical size={16} className="text-black/40" />
      </button>
      {open && (
        <div
          role="menu"
          className={`absolute z-20 mt-1 min-w-[9rem] rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] py-1 shadow-lg ${align === 'right' ? 'right-0' : 'left-0'}`}
        >
          {items.map(item => (
            <button
              key={item.label}
              role="menuitem"
              type="button"
              onClick={() => { setOpen(false); item.onSelect() }}
              className={`flex w-full items-center gap-2 px-3 py-2 text-left text-sm hover:bg-[var(--av-surface)] ${item.danger ? 'text-[var(--av-danger)]' : 'text-[var(--av-text)]'}`}
            >
              <item.icon size={14} />
              {item.label}
            </button>
          ))}
        </div>
      )}
    </div>
  )
}

const formatFileSize = (bytes: number) => {
  if (bytes === 0) return '0 B'
  const k = 1024
  const sizes = ['B', 'KB', 'MB', 'GB']
  const i = Math.floor(Math.log(bytes) / Math.log(k))
  return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i]
}

const formatDate = (date: string) => {
  return formatDateLocale(date, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
  })
}

export default function DocumentsHub() {
  const { staff, loading: authLoading } = useAuth()
  const { showToast } = useToast()
  const canManageDocuments = ['owner', 'admin', 'manager'].includes(String(staff?.role ?? '').toLowerCase())
  const [documents, setDocuments] = useState<Document[]>([])
  const [folders, setFolders] = useState<FolderItem[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [viewMode, setViewMode] = useState<'grid' | 'list'>('grid')
  const [searchQuery, setSearchQuery] = useState('')
  const [currentFolder, setCurrentFolder] = useState<string | null>(null)
  const [showUploadModal, setShowUploadModal] = useState(false)
  const [showNewFolderModal, setShowNewFolderModal] = useState(false)
  const [newFolderName, setNewFolderName] = useState('')
  const [selectedDocuments, setSelectedDocuments] = useState<string[]>([])

  const fetchDocuments = useCallback(async () => {
    const businessId = staff?.business_id
    if (!businessId) {
      setDocuments([])
      return
    }

    try {
      const { data, error } = await supabase
        .from('documents')
        .select('*')
        .eq('business_id', businessId)
        .match(currentFolder ? { folder_id: currentFolder } : {})
        .order('is_starred', { ascending: false })
        .order('updated_at', { ascending: false })

      if (error) {
        console.error('Error loading documents:', error)
        setDocuments([])
        setLoadError('Could not load documents. Please try again.')
        showToast('Could not load documents. Please try again.', 'error')
      } else {
        setDocuments(data || [])
      }
    } catch (error) {
      console.error('Error loading documents:', error)
      setDocuments([])
      setLoadError('Could not load documents. Please try again.')
      showToast('Could not load documents. Please try again.', 'error')
    }
  }, [staff?.business_id, currentFolder, showToast])

  const fetchFolders = useCallback(async () => {
    const businessId = staff?.business_id
    if (!businessId) {
      setFolders([])
      return
    }

    try {
      const { data, error } = await supabase
        .from('document_folders')
        .select('*')
        .eq('business_id', businessId)
        .match(currentFolder ? { parent_id: currentFolder } : {})
        .order('name')

      if (error) {
        console.error('Error loading folders:', error)
        setFolders([])
        setLoadError('Could not load document folders. Please try again.')
        showToast('Could not load document folders. Please try again.', 'error')
      } else {
        setFolders(data || [])
      }
    } catch (error) {
      console.error('Error loading folders:', error)
      setFolders([])
      setLoadError('Could not load document folders. Please try again.')
      showToast('Could not load document folders. Please try again.', 'error')
    }
  }, [staff?.business_id, currentFolder, showToast])

  useEffect(() => {
    if (authLoading) {
      setLoading(true)
      return
    }
    if (!staff?.business_id) {
      setDocuments([])
      setFolders([])
      setLoadError('No active business workspace is available for this account.')
      setLoading(false)
      return
    }

    setLoading(true)
    setLoadError(null)
    void Promise.all([fetchDocuments(), fetchFolders()]).finally(() => setLoading(false))
  }, [authLoading, staff?.business_id, fetchDocuments, fetchFolders])


  const retryLoad = async () => {
    if (!staff?.business_id) {
      setLoadError('No active business workspace is available for this account.')
      return
    }
    setLoading(true)
    setLoadError(null)
    await Promise.all([fetchDocuments(), fetchFolders()])
    setLoading(false)
  }

  const getFileIcon = (type: string) => {
    return FILE_ICONS[type] || FILE_ICONS.default
  }

  const handleCreateFolder = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can organize documents.', 'error')
      return
    }
    if (!staff?.business_id || !newFolderName.trim()) return

    try {
      const newFolder = {
        name: newFolderName,
        business_id: staff.business_id,
        parent_id: currentFolder,
      }

      const { error } = await supabase.from('document_folders').insert([newFolder])
      if (error) {
        console.error('Error creating folder:', error)
        alert('That folder could not be created — please try again.')
        return
      }
      setShowNewFolderModal(false)
      setNewFolderName('')
      await fetchFolders()
    } catch (error) {
      console.error('Error creating folder:', error)
      alert('That folder could not be created — please try again.')
    }
  }

  const toggleStar = async (docId: string) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can change document stars.', 'error')
      return
    }
    const doc = documents.find(d => d.id === docId)
    if (!doc) return
    const next = !doc.is_starred
    const { error } = await supabase.from('documents').update({ is_starred: next }).eq('id', docId).eq('business_id', staff?.business_id)
    if (error) {
      console.error('Error updating document:', error)
      showToast('That star could not be saved — please try again.', 'error')
      return
    }
    setDocuments(prev => prev.map(d => d.id === docId ? { ...d, is_starred: next } : d))
  }

  const handleUpload = async (files: FileList | null) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can upload documents.', 'error')
      return
    }
    if (!staff?.business_id || !files?.length) return

    const validFiles: Array<{ file: File; mimeType: string }> = []
    for (const file of Array.from(files)) {
      const validation = validateDocumentUpload(file)
      if (!validation.ok) {
        showToast(`${file.name}: ${validation.message}`, 'error')
        return
      }
      validFiles.push({ file, mimeType: validation.mimeType })
    }

    setLoading(true)
    let uploadedCount = 0
    try {
      for (const { file, mimeType } of validFiles) {
        const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, '_')
        const path = `${staff.business_id}/${crypto.randomUUID()}-${safeName}`
        const { error: uploadError } = await supabase.storage.from('documents').upload(path, file, {
          contentType: mimeType,
          upsert: false,
        })
        if (uploadError) throw uploadError
        const documentType = file.name.includes('.') ? file.name.split('.').pop()?.toLowerCase() || 'file' : 'file'
        const { data: insertedDocument, error: insertError } = await supabase.from('documents').insert({
          business_id: staff.business_id,
          name: file.name,
          type: documentType,
          size: file.size,
          folder_id: currentFolder,
          url: path,
          mime_type: mimeType,
          is_starred: false,
          category: 'business',
        }).select('id').single()
        if (insertError || !insertedDocument) {
          const { error: storageError } = await supabase.storage.from('documents').remove([path])
          if (storageError) console.error('Rollback failed — an orphaned object remains:', storageError)
          throw insertError || new Error('Could not create the document record.')
        }

        // Keep uploaded business files available to the person-to-person document sharing flow.
        const { error: shareableInsertError } = await supabase.from('company_documents').insert({
          business_id: staff.business_id,
          title: file.name,
          document_type: documentType,
          file_url: path,
          status: 'active',
        })
        if (shareableInsertError) {
          const { error: rollbackError } = await supabase.from('documents').delete().eq('id', insertedDocument.id).eq('business_id', staff.business_id)
          const { error: storageError } = await supabase.storage.from('documents').remove([path])
          if (storageError) console.error('Rollback failed — an orphaned object remains:', storageError)
          if (rollbackError) {
            console.error('Rollback failed — an orphaned document row remains:', rollbackError)
          }
          throw shareableInsertError
        }
        uploadedCount += 1
      }
      setShowUploadModal(false)
      showToast(`${uploadedCount} document${uploadedCount === 1 ? '' : 's'} uploaded successfully.`, 'success')
    } catch (error) {
      console.error('Document upload failed:', error)
      const message = error instanceof Error ? error.message : 'Could not upload the document.'
      showToast(uploadedCount > 0 ? `${uploadedCount} uploaded; the next file failed: ${message}` : message, 'error')
    } finally {
      if (uploadedCount > 0) await fetchDocuments()
      setLoading(false)
    }
  }

  const openDocument = async (doc: Document) => {
    const { data, error } = await supabase.storage.from('documents').createSignedUrl(doc.url, 300)
    if (error || !data?.signedUrl) {
      console.error('Could not open document:', error)
      showToast('This document could not be opened. Please try again.', 'error')
      return
    }
    window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  const downloadDocument = async (doc: Document) => {
    const { data, error } = await supabase.storage.from('documents').createSignedUrl(doc.url, 300, { download: doc.name })
    if (error || !data?.signedUrl) {
      console.error('Could not download document:', error)
      showToast('This document could not be downloaded. Please try again.', 'error')
      return
    }
    window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
  }

  const toggleSelect = (docId: string) => {
    setSelectedDocuments(prev => 
      prev.includes(docId) 
        ? prev.filter(id => id !== docId)
        : [...prev, docId]
    )
  }

  const navigateToFolder = (folderId: string | null) => {
    setCurrentFolder(folderId)
    setSelectedDocuments([])
  }

  /**
   * Delete a document and its storage object. The row is removed first: if
   * that fails the file is still reachable, whereas deleting the file first
   * would leave a row pointing at nothing.
   */
  const deleteDocument = async (doc: Document) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can delete documents.', 'error')
      return
    }
    if (!staff?.business_id) return
    if (!window.confirm(`Delete "${doc.name}"? This cannot be undone.`)) return
    const { error } = await supabase
      .from('documents')
      .delete()
      .eq('id', doc.id)
      .eq('business_id', staff.business_id)
    if (error) {
      console.error('Document delete failed:', error)
      showToast('Could not delete the document. Please try again.', 'error')
      return
    }
    // The row is gone; a storage failure now leaves an orphaned object rather
    // than a row pointing at nothing, so it is reported without undoing the delete.
    const { error: storageError } = await supabase.storage.from('documents').remove([doc.url])
    setDocuments(prev => prev.filter(d => d.id !== doc.id))
    setSelectedDocuments(prev => prev.filter(id => id !== doc.id))
    if (storageError) {
      console.error('Document file cleanup failed:', storageError)
      showToast('Document removed, but its file could not be cleaned up.', 'error')
      return
    }
    showToast('Document deleted.', 'success')
  }

  /** Rename a document in place; the name is the only editable field. */
  const renameDocument = async (doc: Document) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can rename documents.', 'error')
      return
    }
    if (!staff?.business_id) return
    const next = window.prompt('Rename document', doc.name)
    if (next === null) return
    const name = next.trim()
    if (!name || name === doc.name) return
    const { error } = await supabase
      .from('documents')
      .update({ name })
      .eq('id', doc.id)
      .eq('business_id', staff.business_id)
    if (error) {
      console.error('Document rename failed:', error)
      showToast('Could not rename the document. Please try again.', 'error')
      return
    }
    setDocuments(prev => prev.map(d => (d.id === doc.id ? { ...d, name } : d)))
    showToast('Document renamed.', 'success')
  }

  /**
   * Delete a folder. Nested folders cascade (parent_id ON DELETE CASCADE), and
   * documents keep their row but lose the folder link, so nothing is silently
   * destroyed along with the folder.
   */
  const deleteFolder = async (folder: FolderItem) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can delete folders.', 'error')
      return
    }
    if (!staff?.business_id) return
    if (!window.confirm(`Delete folder "${folder.name}"? Its subfolders are removed; documents inside are kept.`)) return
    const { error } = await supabase
      .from('document_folders')
      .delete()
      .eq('id', folder.id)
      .eq('business_id', staff.business_id)
    if (error) {
      console.error('Folder delete failed:', error)
      showToast('Could not delete the folder. Please try again.', 'error')
      return
    }
    setFolders(prev => prev.filter(f => f.id !== folder.id))
    showToast('Folder deleted.', 'success')
  }

  /** Rename a folder in place. */
  const renameFolder = async (folder: FolderItem) => {
    if (!canManageDocuments) {
      showToast('Only workspace owners, admins or managers can rename folders.', 'error')
      return
    }
    if (!staff?.business_id) return
    const next = window.prompt('Rename folder', folder.name)
    if (next === null) return
    const name = next.trim()
    if (!name || name === folder.name) return
    const { error } = await supabase
      .from('document_folders')
      .update({ name })
      .eq('id', folder.id)
      .eq('business_id', staff.business_id)
    if (error) {
      console.error('Folder rename failed:', error)
      showToast('Could not rename the folder. Please try again.', 'error')
      return
    }
    setFolders(prev => prev.map(f => (f.id === folder.id ? { ...f, name } : f)))
    showToast('Folder renamed.', 'success')
  }

  const filteredItems = [...folders, ...documents].filter(item => {
    if ('name' in item) {
      return item.name.toLowerCase().includes(searchQuery.toLowerCase())
    }
    return false
  })

  const stats = {
    totalDocs: documents.length,
    folders: folders.length,
    starred: documents.filter(d => d.is_starred).length,
    totalSize: documents.reduce((acc, d) => acc + d.size, 0),
  }

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="w-8 h-8 border-2 border-[var(--av-primary)] border-t-transparent rounded-full animate-spin" />
      </div>
    )
  }

  if (loading) return <AvenizeState kind="loading" title="Loading documents" description="Loading business files and folders." />
  if (loadError) return <AvenizeState kind="error" title="Documents are unavailable" description={loadError} action={{ label: 'Try again', onClick: retryLoad }} />

  return (
    <div className="p-6">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-black">Documents</h1>
          <p className="text-sm text-black/60 mt-1">
            Manage your business documents and files
          </p>
        </div>
        <div className="flex items-center gap-2">
          {canManageDocuments && (
            <>
              <button
                onClick={() => setShowNewFolderModal(true)}
                className="flex items-center gap-2 px-4 py-2 border border-black/10 rounded-xl font-medium hover:bg-black/5 transition"
              >
                <FolderPlus size={18} />
                New Folder
              </button>
              <button
                onClick={() => setShowUploadModal(true)}
                className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition"
              >
                <Upload size={18} />
                Upload
              </button>
            </>
          )}
        </div>
      </div>

      {!canManageDocuments && (
        <p className="mb-4 text-sm text-black/60">You can view and download business documents. Uploading, starring and organizing files is reserved for workspace owners, admins and managers.</p>
      )}

      {/* Breadcrumb */}
      {currentFolder && (
        <div className="flex items-center gap-2 mb-4 text-sm">
          <button
            onClick={() => navigateToFolder(null)}
            className="text-[var(--av-primary)] hover:underline"
          >
            All Documents
          </button>
          <span className="text-black/40">/</span>
          <span className="text-black/60">Current Folder</span>
        </div>
      )}

      {/* Stats */}
      <div className="grid grid-cols-4 gap-4 mb-6">
        <div className="bg-white rounded-xl p-4 shadow-sm">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-lg bg-[var(--av-primary)]/10 flex items-center justify-center">
              <File size={20} className="text-[var(--av-primary)]" />
            </div>
            <div>
              <p className="text-2xl font-bold">{stats.totalDocs}</p>
              <p className="text-xs text-black/60">Documents</p>
            </div>
          </div>
        </div>
        <div className="bg-white rounded-xl p-4 shadow-sm">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-lg bg-[var(--av-primary-subtle)] flex items-center justify-center">
              <Folder size={20} className="text-[var(--av-text)]" />
            </div>
            <div>
              <p className="text-2xl font-bold">{stats.folders}</p>
              <p className="text-xs text-black/60">Folders</p>
            </div>
          </div>
        </div>
        <div className="bg-white rounded-xl p-4 shadow-sm">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-lg bg-[#FBBC05]/10 flex items-center justify-center">
              <Star size={20} className="text-[#FBBC05]" />
            </div>
            <div>
              <p className="text-2xl font-bold">{stats.starred}</p>
              <p className="text-xs text-black/60">Starred</p>
            </div>
          </div>
        </div>
        <div className="bg-white rounded-xl p-4 shadow-sm">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-lg bg-[#34A853]/10 flex items-center justify-center">
              <Download size={20} className="text-[#34A853]" />
            </div>
            <div>
              <p className="text-2xl font-bold">{formatFileSize(stats.totalSize)}</p>
              <p className="text-xs text-black/60">Total Size</p>
            </div>
          </div>
        </div>
      </div>

      {/* Search & View */}
      <div className="bg-white rounded-xl p-4 shadow-sm mb-6">
        <div className="flex items-center gap-4">
          <div className="flex-1 relative">
            <Search size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-black/40" />
            <input
              type="text"
              placeholder="Search documents..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              className="w-full pl-10 pr-4 py-2 bg-[#F8F9FA] rounded-xl border-0 focus:ring-2 focus:ring-[var(--av-primary)] transition"
            />
          </div>
          <div className="flex items-center gap-1 bg-[#F8F9FA] rounded-xl p-1">
            <button
              onClick={() => setViewMode('grid')}
              className={`p-2 rounded-lg transition ${viewMode === 'grid' ? 'bg-white shadow-sm' : ''}`}
            >
              <Grid size={18} className={viewMode === 'grid' ? 'text-[var(--av-primary)]' : 'text-black/40'} />
            </button>
            <button
              onClick={() => setViewMode('list')}
              className={`p-2 rounded-lg transition ${viewMode === 'list' ? 'bg-white shadow-sm' : ''}`}
            >
              <List size={18} className={viewMode === 'list' ? 'text-[var(--av-primary)]' : 'text-black/40'} />
            </button>
          </div>
        </div>
      </div>

      {/* Documents Grid/List */}
      {filteredItems.length === 0 ? (
        <EmptyState
          icon={File}
          title="No documents"
          description={searchQuery ? "Try a different search" : canManageDocuments ? "Upload your first document or create a folder" : "No documents yet. Ask a workspace owner, admin or manager to add the first file."}
          action={canManageDocuments ? {
            label: "Upload Document",
            onClick: () => setShowUploadModal(true)
          } : undefined}
          gamified={!searchQuery}
          hint={!searchQuery && canManageDocuments ? "Your documents hub is the single source of truth for contracts, invoices, and records — your first upload builds the searchable library." : undefined}
          tip={!searchQuery && canManageDocuments ? "Drag a file in or create a folder — you can organize and share from here anytime." : undefined}
        />
      ) : viewMode === 'grid' ? (
        <div className="grid grid-cols-4 gap-4">
          {/* Folders */}
          {folders.map(folder => {
              return (
              <div
                key={folder.id}
                onClick={() => navigateToFolder(folder.id)}
                className="bg-white rounded-xl p-4 shadow-sm hover:shadow-md transition cursor-pointer group"
              >
                <div className="flex items-start justify-between mb-2">
                  <div className="w-12 h-12 rounded-xl bg-[var(--av-primary-subtle)] flex items-center justify-center">
                    <Folder size={24} className="text-[var(--av-text)]" />
                  </div>
                  {canManageDocuments && (
                    <div className="opacity-0 group-hover:opacity-100 focus-within:opacity-100 transition">
                      <RowMenu items={[
                        { label: 'Rename', icon: Pencil, onSelect: () => renameFolder(folder) },
                        { label: 'Delete', icon: Trash2, onSelect: () => deleteFolder(folder), danger: true },
                      ]} />
                    </div>
                  )}
                </div>
                <h3 className="font-medium text-black truncate">{folder.name}</h3>
                <p className="text-xs text-black/60 mt-1">Folder</p>
              </div>
              )
          })}
          {/* Documents */}
          {documents.map(doc => {
            const Icon = getFileIcon(doc.type)
            return (
              <div
                key={doc.id}
                className="bg-white rounded-xl p-4 shadow-sm hover:shadow-md transition group"
              >
                <div className="flex items-start justify-between mb-2">
                  <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)]/10 flex items-center justify-center">
                    <Icon size={24} className="text-[var(--av-primary)]" />
                  </div>
                  <div className="flex items-center gap-1">
                    {canManageDocuments && (
                      <button
                        onClick={(e) => { e.stopPropagation(); toggleStar(doc.id) }}
                        aria-label={doc.is_starred ? `Unstar ${doc.name}` : `Star ${doc.name}`}
                        className="p-1 opacity-0 group-hover:opacity-100 focus-visible:opacity-100 transition"
                      >
                        <Star size={16} className={doc.is_starred ? 'text-[#FBBC05] fill-[#FBBC05]' : 'text-black/40'} />
                      </button>
                    )}
                    <div className="opacity-0 group-hover:opacity-100 focus-within:opacity-100 transition">
                      <RowMenu items={[
                        { label: 'Open', icon: Eye, onSelect: () => openDocument(doc) },
                        { label: 'Download', icon: Download, onSelect: () => downloadDocument(doc) },
                        ...(canManageDocuments ? [
                          { label: 'Rename', icon: Pencil, onSelect: () => renameDocument(doc) },
                          { label: 'Delete', icon: Trash2, onSelect: () => deleteDocument(doc), danger: true },
                        ] : []),
                      ]} />
                    </div>
                  </div>
                </div>
                <h3 className="font-medium text-black truncate" title={doc.name}>{doc.name}</h3>
                <div className="flex items-center gap-2 mt-1 text-xs text-black/60">
                  <span>{formatFileSize(doc.size)}</span>
                  <span>•</span>
                  <span>{formatDate(doc.updated_at)}</span>
                </div>
              </div>
            )
          })}
        </div>
      ) : (
        <div className="bg-white rounded-xl shadow-sm overflow-hidden">
          <table className="w-full">
            <thead className="bg-[#F8F9FA]">
              <tr>
                <th className="px-4 py-3 text-left text-xs font-medium text-black/60 uppercase w-8">
                  <input type="checkbox" className="rounded" />
                </th>
                <th className="px-4 py-3 text-left text-xs font-medium text-black/60 uppercase">Name</th>
                <th className="px-4 py-3 text-left text-xs font-medium text-black/60 uppercase">Size</th>
                <th className="px-4 py-3 text-left text-xs font-medium text-black/60 uppercase">Modified</th>
                <th className="px-4 py-3 text-right text-xs font-medium text-black/60 uppercase">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-black/5">
              {folders.map(folder => (
                <tr key={folder.id} className="hover:bg-[#F8F9FA]/50 transition cursor-pointer" onClick={() => navigateToFolder(folder.id)}>
                  <td className="px-4 py-3" onClick={(e) => e.stopPropagation()}>
                    <input type="checkbox" className="rounded" />
                  </td>
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-3">
                      <Folder size={20} className="text-[var(--av-text)]" />
                      <span className="font-medium text-black">{folder.name}</span>
                    </div>
                  </td>
                  <td className="px-4 py-3 text-sm text-black/60">—</td>
                  <td className="px-4 py-3 text-sm text-black/60">{formatDate(folder.created_at)}</td>
                  <td className="px-4 py-3">
                    <div className="flex justify-end">
                      <RowMenu items={[
                        { label: 'Rename', icon: Pencil, onSelect: () => renameFolder(folder) },
                        { label: 'Delete', icon: Trash2, onSelect: () => deleteFolder(folder), danger: true },
                      ]} />
                    </div>
                  </td>
                </tr>
              ))}
              {documents.map(doc => {
                const Icon = getFileIcon(doc.type)
                return (
                  <tr key={doc.id} className="hover:bg-[#F8F9FA]/50 transition">
                    <td className="px-4 py-3">
                      <input 
                        type="checkbox" 
                        className="rounded"
                        checked={selectedDocuments.includes(doc.id)}
                        onChange={() => toggleSelect(doc.id)}
                      />
                    </td>
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-3">
                        <Icon size={20} className="text-[var(--av-primary)]" />
                        <span className="font-medium text-black">{doc.name}</span>
                        {doc.is_starred && <Star size={14} className="text-[#FBBC05] fill-[#FBBC05]" />}
                      </div>
                    </td>
                    <td className="px-4 py-3 text-sm text-black/60">{formatFileSize(doc.size)}</td>
                    <td className="px-4 py-3 text-sm text-black/60">{formatDate(doc.updated_at)}</td>
                    <td className="px-4 py-3">
                      <div className="flex items-center justify-end gap-1">
                        <button onClick={() => openDocument(doc)} className="p-2 hover:bg-black/5 rounded-lg transition" title="Open">
                          <Eye size={16} className="text-black/60" />
                        </button>
                        <button onClick={() => downloadDocument(doc)} className="p-2 hover:bg-black/5 rounded-lg transition" title="Download">
                          <Download size={16} className="text-black/60" />
                        </button>
                        {canManageDocuments && <RowMenu items={[
                          { label: 'Rename', icon: Pencil, onSelect: () => renameDocument(doc) },
                          { label: 'Delete', icon: Trash2, onSelect: () => deleteDocument(doc), danger: true },
                        ]} />}
                      </div>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      )}

      {/* New Folder Modal */}
      <Modal
        isOpen={showNewFolderModal}
        onClose={() => {
          setShowNewFolderModal(false)
          setNewFolderName('')
        }}
        title="Create New Folder"
        footer={
          <div className="px-6 pb-5">
            <AvenizeActionFooter
              secondary={{ label: 'Cancel', onClick: () => setShowNewFolderModal(false) }}
              primary={{ label: 'Create', type: 'submit', form: 'form-showNewFolderModal' }}
            />
          </div>
        }
      >
        <form id="form-showNewFolderModal" onSubmit={handleCreateFolder} className="p-6">
          <div className="mb-4">
            <label className="block text-sm font-medium mb-1">Folder Name</label>
            <input
              type="text"
              required
              value={newFolderName}
              onChange={(e) => setNewFolderName(e.target.value)}
              className="w-full px-4 py-2 rounded-xl border border-black/10 focus:ring-2 focus:ring-[var(--av-primary)] transition"
              placeholder="e.g., Contracts 2025"
              autoFocus
            />
          </div>
        </form>
      </Modal>

      {/* Upload Modal */}
      <Modal
        isOpen={showUploadModal}
        onClose={() => setShowUploadModal(false)}
        title="Upload Documents"
      >
        <div className="p-6">
          <label className="block border-2 border-dashed border-[var(--av-primary)]/30 rounded-xl p-8 text-center hover:border-[var(--av-primary)]/50 transition cursor-pointer">
            <Upload size={48} className="mx-auto text-[var(--av-primary)] mb-4" />
            <p className="font-medium text-black mb-2">Choose files to upload</p>
            <p className="text-sm text-black/60">PDF, Office, ODF, text and image files up to 25MB each</p>
            <input type="file" multiple className="sr-only" accept={DOCUMENT_UPLOAD_ACCEPT} onChange={(e) => handleUpload(e.target.files)} />
          </label>
          <button
            onClick={() => setShowUploadModal(false)}
            className="w-full mt-4 px-4 py-2 border border-black/10 rounded-xl font-medium hover:bg-black/5 transition"
          >
            Cancel
          </button>
        </div>
      </Modal>
    </div>
  )
}
