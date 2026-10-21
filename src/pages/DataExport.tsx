import { formatDate, formatNumber } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Download, FileText, FileSpreadsheet, FileJson, File,
  Clock, CheckCircle, XCircle, RefreshCw, Plus, DownloadCloud
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { getUserExports, type ExportOptions } from '../lib/auditLogger'
import { supabase } from '../lib/supabase'

interface ExportRecord {
  id: string
  export_type: string
  entity_type: string
  format: string
  status: string
  file_name: string
  record_count: number
  created_at: string
  completed_at: string
  download_count: number
  expires_at: string
  business_id?: string | null
  storage_path?: string | null
}

const ENTITY_OPTIONS = [
  { value: 'contacts', label: 'Contacts', table: 'contacts' },
  { value: 'tasks', label: 'Tasks', table: 'tasks' },
  { value: 'staff', label: 'Staff', table: 'staff' },
  { value: 'invoices', label: 'Invoices', table: 'invoices' },
  { value: 'quotes', label: 'Quotes', table: 'quotes' },
  { value: 'projects', label: 'Projects', table: 'projects' },
  { value: 'payments', label: 'Payments', table: 'payments' },
  { value: 'inventory', label: 'Inventory', table: 'inventory_items' },
  { value: 'documents', label: 'Documents', table: 'documents' },
  { value: 'all', label: 'Full Backup', table: null },
]

const FORMAT_OPTIONS = [
  { value: 'csv', label: 'CSV', icon: FileSpreadsheet, desc: 'For Excel, Google Sheets' },
  { value: 'json', label: 'JSON', icon: FileJson, desc: 'For developers' },
]

// Convert data to CSV
function convertToCSV(data: Record<string, any>[]): string {
  if (data.length === 0) return ''
  
  const headers = Object.keys(data[0])
  const csvRows = [
    headers.join(','),
    ...data.map(row => 
      headers.map(header => {
        const value = row[header]
        // Escape quotes and wrap in quotes if contains comma
        if (value === null || value === undefined) return ''
        const str = String(value)
        if (str.includes(',') || str.includes('"') || str.includes('\n')) {
          return `"${str.replace(/"/g, '""')}"`
        }
        return str
      }).join(',')
    )
  ]
  
  return csvRows.join('\n')
}

// Download file
function downloadFile(content: string, filename: string, mimeType: string) {
  const blob = new Blob([content], { type: mimeType })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  document.body.appendChild(link)
  link.click()
  document.body.removeChild(link)
  URL.revokeObjectURL(url)
}

export default function DataExportPage() {
  const { staff } = useAuth()
  const [exports, setExports] = useState<ExportRecord[]>([])
  const [loading, setLoading] = useState(true)
  const [showModal, setShowModal] = useState(false)
  const [exporting, setExporting] = useState(false)
  const [exportForm, setExportForm] = useState<ExportOptions>({
    entityType: 'contacts',
    format: 'csv',
  })
  const exportListRequest = useRef(0)
  // Filter at render time too, so the previous tenant's history cannot flash
  // during the effect turn when the active business changes.
  const visibleExports = staff?.business_id
    ? exports.filter(item => item.business_id === staff.business_id)
    : []

  useEffect(() => {
    loadExports()
  }, [staff?.business_id])

  async function loadExports() {
    const requestId = ++exportListRequest.current
    const businessId = staff?.business_id
    if (!businessId) {
      // Clear tenant-specific metadata immediately when membership is absent.
      setExports([])
      setLoading(false)
      return
    }
    setLoading(true)

    try {
      const data = await getUserExports(50, businessId)
      // A slower response for a previously selected business must never replace
      // the current business's export list.
      if (requestId !== exportListRequest.current) return
      setExports((data as ExportRecord[]).filter(item => item.business_id === businessId))
    } catch (e) {
      if (requestId !== exportListRequest.current) return
      console.error('Failed to load exports:', e)
      setExports([])
    } finally {
      if (requestId === exportListRequest.current) setLoading(false)
    }
  }

  // Export permission is a server-side decision. Do not fetch rows first and
  // rely on a later data_exports INSERT policy to reject the export: by then
  // unauthorized data may already have been delivered to the browser.
  async function assertScopedExportAllowed(entityType: string) {
    if (!staff?.business_id) throw new Error('Business membership required.')
    const { data, error } = await supabase.rpc('can_export_scoped_data', {
      p_business_id: staff.business_id,
      p_entity_type: entityType,
    })
    if (error) {
      console.error('Scoped export authorization check failed:', error)
      throw new Error('Export authorization could not be verified. Please try again later.')
    }
    if (data !== true) {
      throw new Error('Your role does not have permission to export this business data.')
    }
  }

  // Fetch data for export
  async function fetchExportData(entityType: string): Promise<Record<string, any>[]> {
    if (!staff?.business_id) return []
    
    const entityOption = ENTITY_OPTIONS.find(e => e.value === entityType)

    // Full backup: export every entity table into a single flat list with
    // an `__entity` discriminator so the backup is restorable / inspectable.
    if (entityType === 'all') {
      const out: Record<string, any>[] = []
      for (const opt of ENTITY_OPTIONS) {
        if (!opt.table) continue
        const { data, error } = await supabase
          .from(opt.table)
          .select('*')
          .eq('business_id', staff.business_id)
          .limit(10000)
        if (error) {
          console.error(`Full backup query failed for ${opt.table}`, error)
          throw new Error(`Export query failed for ${opt.table}; no export was produced.`)
        }
        for (const row of data || []) out.push({ __entity: opt.value, ...row })
      }
      return out
    }

    if (!entityOption?.table) return []

    try {
      const { data, error } = await supabase
        .from(entityOption.table)
        .select('*')
        .eq('business_id', staff.business_id)
        .limit(10000)

      if (error) throw error
      return data || []
    } catch (e) {
      console.error('Failed to fetch data:', e)
      throw new Error('Export query failed; no export was produced.')
    }
  }

  // Handle download of completed export
  async function handleDownload(exportRecord: ExportRecord) {
    if (!staff?.business_id) return

    // A stored artifact must be authorized at download time too. Records may
    // outlive a role change or business switch, so never rely on the permission
    // check that happened when the export was created.
    if (!exportRecord.business_id || exportRecord.business_id !== staff.business_id) {
      throw new Error('This export does not belong to the currently selected business.')
    }
    if (exportRecord.entity_type === 'all') {
      const { data: allowed, error } = await supabase.rpc('can_export_business_data', {
        p_business_id: staff.business_id,
      })
      if (error || allowed !== true) {
        throw new Error('Full business backup requires current owner or admin authority.')
      }
    } else {
      await assertScopedExportAllowed(exportRecord.entity_type)
    }

    if (exportRecord.storage_path) {
      const { data, error } = await supabase.storage
        .from('data-exports')
        // Existing signed URLs remain usable until expiry even after role changes.
        // Limit newly issued links to five minutes.
        .createSignedUrl(exportRecord.storage_path, 300, { download: exportRecord.file_name || undefined })
      if (error || !data?.signedUrl) {
        alert('This export is no longer available. Please create a new export.')
        return
      }
      window.open(data.signedUrl, '_blank', 'noopener,noreferrer')
      return
    }

    // Legacy exports created before the server-side export path must still
    // pass the same role gate before any rows are fetched into the browser.
    if (exportRecord.entity_type === 'all') {
      const { data: allowed, error } = await supabase.rpc('can_export_business_data', {
        p_business_id: staff.business_id,
      })
      if (error || allowed !== true) {
        throw new Error('Full business backup requires owner or admin authority.')
      }
    } else {
      await assertScopedExportAllowed(exportRecord.entity_type)
    }
    const data = await fetchExportData(exportRecord.entity_type)
    if (data.length === 0) {
      alert('No data to export')
      return
    }

    const timestamp = new Date().toISOString().split('T')[0]
    const filename = `${exportRecord.entity_type}_export_${timestamp}`
    if (exportRecord.export_type === 'csv') {
      downloadFile(convertToCSV(data), `${filename}.csv`, 'text/csv')
    } else if (exportRecord.export_type === 'json') {
      downloadFile(JSON.stringify(data, null, 2), `${filename}.json`, 'application/json')
    }
  }

  // Authorization checks can reject during a download (role change, expired
  // session, or unavailable permission RPC). Convert those failures into a
  // visible, actionable message instead of an unhandled promise rejection.
  async function handleDownloadSafely(exportRecord: ExportRecord) {
    try {
      await handleDownload(exportRecord)
    } catch (e: any) {
      console.error('Export download failed:', e)
      alert(e?.message || 'Could not download this export. Please try again.')
    }
  }

  async function handleExport() {
    if (!staff?.business_id) return
    setExporting(true)

    try {
      if (exportForm.entityType === 'all') {
        const { data, error } = await supabase.functions.invoke('export-business-data', {
          // Name the business explicitly: the caller may belong to several, and
          // the function must not infer one from an arbitrary membership row.
          body: { entityType: 'all', format: 'jsonl.gz', businessId: staff.business_id },
        })

        if (error) throw error
        if (!data?.ok) {
          throw new Error(data?.error || 'The full export could not be completed')
        }

        setShowModal(false)
        await loadExports()

        if (data.download_url) {
          window.open(data.download_url, '_blank', 'noopener,noreferrer')
        }
        return
      }

      // Authorization must succeed before any rows are read into the browser.
      // The database INSERT policy is a second boundary, not the first check.
      await assertScopedExportAllowed(exportForm.entityType)
      // Fetch first: if the query fails, do not create a misleading export
      // record that can remain stuck in "processing" or appear empty/completed.
      const exportData = await fetchExportData(exportForm.entityType)

      const { data, error } = await supabase
        .from('data_exports')
        .insert({
          business_id: staff.business_id,
          user_id: staff.user_id,
          export_type: exportForm.format,
          entity_type: exportForm.entityType,
          filters: exportForm.filters || {},
          status: 'processing',
        })
        .select('id')
        .single()

      if (error) throw error
      const timestamp = new Date().toISOString().split('T')[0]
      const filename = `${exportForm.entityType}_export_${timestamp}`

      const { error: updateError } = await supabase
        .from('data_exports')
        .update({
          status: 'completed',
          file_name: `${filename}.${exportForm.format}`,
          record_count: exportData.length,
          completed_at: new Date().toISOString(),
          expires_at: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString(),
        })
        .eq('id', data.id)

      if (updateError) throw updateError

      if (exportForm.format === 'csv') {
        downloadFile(convertToCSV(exportData), `${filename}.csv`, 'text/csv')
      } else if (exportForm.format === 'json') {
        downloadFile(JSON.stringify(exportData, null, 2), `${filename}.json`, 'application/json')
      }

      setShowModal(false)
      await loadExports()
    } catch (e: any) {
      console.error('Export failed:', e)
      alert(e?.message || 'Export failed. Please try again.')
    } finally {
      setExporting(false)
    }
  }

  const formatIcons: Record<string, any> = {
    csv: FileSpreadsheet,
    excel: FileSpreadsheet,
    json: FileJson,
    pdf: File,
  }

  const statusConfig: Record<string, { icon: any; color: string; text: string }> = {
    pending: { icon: Clock, color: 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]', text: 'Pending' },
    processing: { icon: RefreshCw, color: 'text-blue-500 bg-[var(--av-primary-soft)]', text: 'Processing' },
    completed: { icon: CheckCircle, color: 'text-[var(--av-success)] bg-[var(--av-success-soft)]', text: 'Completed' },
    failed: { icon: XCircle, color: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]', text: 'Failed' },
  }

  return (
    <div className="max-w-7xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-success)] flex items-center justify-center">
            <Download size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Data Export</h1>
            <p className="text-sm text-black">Export business data without browser row limits or silent table skips</p>
          </div>
        </div>
        <button
          onClick={() => setShowModal(true)}
          className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
        >
          <Plus size={16} />
          New Export
        </button>
      </div>

      {/* Quick Export Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        {ENTITY_OPTIONS.slice(0, 4).map((entity) => (
          <button
            key={entity.value}
            onClick={() => {
              setExportForm({ ...exportForm, entityType: entity.value })
              setShowModal(true)
            }}
            className="p-4 bg-white rounded-xl hover:shadow-lg transition text-left"
          >
            <div className="w-10 h-10 rounded-lg bg-emerald-50 flex items-center justify-center mb-3">
              <DownloadCloud size={20} className="text-emerald-500" />
            </div>
            <div className="font-medium text-sm">{entity.label}</div>
            <div className="text-xs text-black mt-1">Quick export</div>
          </button>
        ))}
      </div>

      {/* Recent Exports */}
      <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
        <div className="p-4 border-b border-black/[0.06]">
          <h2 className="font-semibold">Recent Exports</h2>
        </div>

        {loading ? (
          <div className="p-12 text-center text-black">
            <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
            Loading exports...
          </div>
        ) : visibleExports.length === 0 ? (
          <div className="p-12 text-center text-black">
            <Download size={32} className="mx-auto mb-2" />
            <p>No exports yet</p>
            <p className="text-sm mt-1">Create your first export to get started</p>
          </div>
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {visibleExports.map((exp) => {
              const Icon = formatIcons[exp.export_type] || FileText
              const status = statusConfig[exp.status] || statusConfig.pending

              return (
                <div key={exp.id} className="p-4 hover:bg-black/10 transition">
                  <div className="flex items-center gap-4">
                    <div className="w-12 h-12 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center">
                      <Icon size={24} className="text-blue-500" />
                    </div>
                    <div className="flex-1">
                      <div className="flex items-center gap-2">
                        <span className="font-medium">{exp.entity_type}</span>
                        <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs ${status.color}`}>
                          <status.icon size={12} className={exp.status === 'processing' ? 'animate-spin' : ''} />
                          {status.text}
                        </span>
                      </div>
                      <div className="flex items-center gap-4 mt-1 text-sm text-black">
                        <span className="uppercase">{exp.export_type}</span>
                        <span>•</span>
                        <span>{formatNumber(exp.record_count ?? 0) || 0} records</span>
                        <span>•</span>
                        <span>{formatDate(new Date(exp.created_at))}</span>
                      </div>
                    </div>
                    <div className="text-right">
                      {exp.status === 'completed' && (
                        <button 
                          onClick={() => void handleDownloadSafely(exp)}
                          className="px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm flex items-center gap-2 hover:bg-[var(--av-primary, #4285F4)]/90 transition"
                        >
                          <Download size={16} />
                          Download
                        </button>
                      )}
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </div>

      {/* Export Modal */}
      {showModal && (
        <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl shadow-2xl w-full max-w-lg">
            <div className="p-6 border-b border-black/[0.06]">
              <h2 className="text-xl font-bold">Export Data</h2>
              <p className="text-sm text-black mt-1">Select what you want to export</p>
            </div>

            <div className="p-6 space-y-6">
              {/* Entity Selection */}
              <div>
                <label className="block text-sm font-medium mb-2">What to Export</label>
                <select
                  value={exportForm.entityType}
                  onChange={(e) => setExportForm({ ...exportForm, entityType: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-black/10"
                >
                  {ENTITY_OPTIONS.map(opt => (
                    <option key={opt.value} value={opt.value}>{opt.label}</option>
                  ))}
                </select>
              </div>

              {/* Format Selection */}
              <div>
                <label className="block text-sm font-medium mb-2">Export Format</label>
                <div className="grid grid-cols-2 gap-3">
                  {FORMAT_OPTIONS.map(format => {
                    const Icon = format.icon
                    const isSelected = exportForm.format === format.value
                    return (
                      <button
                        key={format.value}
                        onClick={() => setExportForm({ ...exportForm, format: format.value as ExportOptions['format'] })}
                        className={`p-4 rounded-xl border-2 text-left transition ${
                          isSelected 
                            ? 'border-[var(--av-primary, #4285F4)] bg-[var(--av-primary, #4285F4)]/5' 
                            : 'border-black/10 hover:border-black/20'
                        }`}
                      >
                        <Icon size={24} className={isSelected ? 'text-[var(--av-primary, #4285F4)]' : 'text-black'} />
                        <div className="font-medium mt-2">{format.label}</div>
                        <div className="text-xs text-black mt-1">{format.desc}</div>
                      </button>
                    )
                  })}
                </div>
              </div>

              {/* Note */}
              <div className="p-4 bg-[var(--av-warning-soft)] rounded-xl">
                <p className="text-sm text-amber-800">
                  <strong>Note:</strong> Full backups are generated server-side from the business data model. Sensitive platform credentials are excluded and every included table is reported in the export manifest. Exports are stored for 7 days.
                </p>
              </div>
            </div>

            <div className="p-6 border-t border-black/[0.06] flex gap-3">
              <button
                onClick={() => setShowModal(false)}
                className="flex-1 px-4 py-3 rounded-xl border border-black/10 font-medium"
              >
                Cancel
              </button>
              <button
                onClick={handleExport}
                disabled={exporting}
                className="flex-1 px-4 py-3 rounded-xl bg-[var(--av-primary, #4285F4)] text-white font-medium flex items-center justify-center gap-2"
              >
                {exporting ? (
                  <>
                    <RefreshCw size={16} className="animate-spin" />
                    Processing...
                  </>
                ) : (
                  <>
                    <Download size={16} />
                    Export
                  </>
                )}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
