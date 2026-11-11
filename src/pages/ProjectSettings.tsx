import { AvenizeState } from '../components/AvenizeState'
import { useState, useEffect, useRef } from 'react'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import {
  Plus, Edit2, Trash2, GripVertical,
  Check, X, Palette
} from 'lucide-react'

type JobType = {
  id: string
  label: string
  color: string
  sort_order: number
  is_active: boolean
}

const COLORS = [
  { id: 'indigo', value: '#111111', label: 'Indigo' },
  { id: 'green', value: '#10B981', label: 'Green' },
  { id: 'amber', value: '#F59E0B', label: 'Amber' },
  { id: 'neutral', value: '#111111', label: 'Neutral' },
  { id: 'red', value: '#EF4444', label: 'Red' },
  { id: 'blue', value: '#3B82F6', label: 'Blue' },
  { id: 'pink', value: '#71717A', label: 'Pink' },
  { id: 'cyan', value: '#06B6D4', label: 'Cyan' },
]

export default function ProjectSettings() {
  const { activeBusinessId } = useBusiness()
  const businessId = activeBusinessId ?? null
  const activeBusinessRef = useRef(businessId)
  activeBusinessRef.current = businessId
  const loadRequestId = useRef(0)
  const { showToast } = useToast()
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [jobTypes, setJobTypes] = useState<JobType[]>([])
  const [editingId, setEditingId] = useState<string | null>(null)
  const [newLabel, setNewLabel] = useState('')
  const [newColor, setNewColor] = useState('#111111')
  const [showNewForm, setShowNewForm] = useState(false)

  useEffect(() => {
    setJobTypes([])
    setEditingId(null)
    setNewLabel('')
    setShowNewForm(false)
    if (!businessId) { setLoading(false); return }
    void loadJobTypes(businessId)
  }, [businessId])

  const loadJobTypes = async (targetBusinessId: string) => {
    const requestId = ++loadRequestId.current
    setLoading(true)
    try {
      const { data, error } = await supabase
        .from('job_types')
        .select('*')
        .eq('business_id', targetBusinessId)
        .order('sort_order', { ascending: true })

      if (error) throw error
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) setJobTypes((data as JobType[]) ?? [])
    } catch (err) {
      console.error('Failed to load job types:', err)
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) showToast('Failed to load job types', 'error')
    } finally {
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) setLoading(false)
    }
  }

  const addJobType = async () => {
    if (!businessId || !newLabel.trim()) return
    const targetBusinessId = businessId

    setSaving(true)
    try {
      const { error } = await supabase
        .from('job_types')
        .insert({
          business_id: targetBusinessId,
          label: newLabel.trim(),
          color: newColor,
          sort_order: jobTypes.length,
          is_active: true,
        })

      if (error) throw error

      if (activeBusinessRef.current !== targetBusinessId) { showToast('Job type added in your previous workspace.', 'success'); return }
      await loadJobTypes(targetBusinessId)
      setNewLabel('')
      setNewColor('#111111')
      setShowNewForm(false)
      showToast('Job type added', 'success')
    } catch (err) {
      console.error('Failed to add job type:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to add job type', 'error')
    } finally {
      setSaving(false)
    }
  }

  const updateJobType = async (id: string, label: string, color: string) => {
    if (!businessId || !jobTypes.some(item => item.id === id)) return
    if (!label.trim()) return
    const targetBusinessId = businessId

    setSaving(true)
    try {
      const { error } = await supabase
        .from('job_types')
        .update({ label: label.trim(), color })
        .eq('id', id)
        .eq('business_id', targetBusinessId)

      if (error) throw error

      if (activeBusinessRef.current !== targetBusinessId) { showToast('Job type updated in your previous workspace.', 'success'); return }
      await loadJobTypes(targetBusinessId)
      setEditingId(null)
      showToast('Job type updated', 'success')
    } catch (err) {
      console.error('Failed to update job type:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to update job type', 'error')
    } finally {
      setSaving(false)
    }
  }

  const deleteJobType = async (id: string) => {
    if (!businessId || !jobTypes.some(item => item.id === id)) return
    const targetBusinessId = businessId
    if (!confirm('Are you sure you want to delete this job type?')) return

    setSaving(true)
    try {
      const { error } = await supabase
        .from('job_types')
        .delete()
        .eq('id', id)
        .eq('business_id', targetBusinessId)

      if (error) throw error

      if (activeBusinessRef.current !== targetBusinessId) { showToast('Job type deleted in your previous workspace.', 'success'); return }
      await loadJobTypes(targetBusinessId)
      showToast('Job type deleted', 'success')
    } catch (err) {
      console.error('Failed to delete job type:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to delete job type', 'error')
    } finally {
      setSaving(false)
    }
  }

  const toggleActive = async (jobType: JobType) => {
    if (!businessId || !jobTypes.some(item => item.id === jobType.id)) return
    const targetBusinessId = businessId

    setSaving(true)
    try {
      const { error } = await supabase
        .from('job_types')
        .update({ is_active: !jobType.is_active })
        .eq('id', jobType.id)
        .eq('business_id', targetBusinessId)

      if (error) throw error

      if (activeBusinessRef.current !== targetBusinessId) { showToast('Job type changed in your previous workspace.', 'success'); return }
      await loadJobTypes(targetBusinessId)
      showToast(jobType.is_active ? 'Job type disabled' : 'Job type enabled', 'success')
    } catch (err) {
      console.error('Failed to toggle job type:', err)
      if (activeBusinessRef.current === targetBusinessId) showToast('Failed to update job type', 'error')
    } finally {
      setSaving(false)
    }
  }

  if (!businessId) return <AvenizeState kind="empty" title="Choose a business workspace" description="Select a subsidiary to manage its project categories." />

  return (
    <div className="pb-20">
      <h1 className="text-xl font-medium text-[var(--av-text)] mb-6">Project Settings</h1>

      {/* Job Types Section */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
        <div className="p-4 border-b border-[var(--av-border)]">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-subtle)] flex items-center justify-center">
                <Palette size={18} className="text-[var(--av-text-secondary)]" />
              </div>
              <div>
                <h2 className="font-medium">Job Types</h2>
                <p className="text-xs text-[var(--av-text)]">Manage project/job categories for your business</p>
              </div>
            </div>
            {!showNewForm && (
              <button
                onClick={() => setShowNewForm(true)}
                className="flex items-center gap-2 px-3 py-1.5 bg-[var(--av-primary, #111111)] text-white rounded-lg text-sm font-medium"
              >
                <Plus size={16} />
                Add Type
              </button>
            )}
          </div>
        </div>

        {/* New Job Type Form */}
        {showNewForm && (
          <div className="p-4 bg-[var(--av-surface-elevated)] border-b border-[var(--av-border)]">
            <div className="flex items-end gap-3">
              <div className="flex-1">
                <label className="block text-xs font-medium text-[var(--av-text)] mb-1">Label</label>
                <input
                  type="text"
                  value={newLabel}
                  onChange={(e) => setNewLabel(e.target.value)}
                  placeholder="e.g., Consulting, Construction"
                  className="w-full px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm"
                  autoFocus
                />
              </div>
              <div>
                <label className="block text-xs font-medium text-[var(--av-text)] mb-1">Color</label>
                <div className="flex gap-1">
                  {COLORS.map(c => (
                    <button
                      key={c.id}
                      onClick={() => setNewColor(c.value)}
                      className={`w-6 h-6 rounded-full ${newColor === c.value ? 'ring-2 ring-offset-2 ring-black' : ''}`}
                      style={{ backgroundColor: c.value }}
                      title={c.label}
                    />
                  ))}
                </div>
              </div>
              <button
                onClick={addJobType}
                disabled={saving || !newLabel.trim()}
                className="p-2 bg-[var(--av-success-soft)]0 text-white rounded-lg disabled:opacity-50"
              >
                <Check size={18} />
              </button>
              <button
                onClick={() => { setShowNewForm(false); setNewLabel(''); setNewColor('#111111'); }}
                className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"
              >
                <X size={18} />
              </button>
            </div>
          </div>
        )}

        {/* Job Types List */}
        {loading ? (
          <AvenizeState kind="loading" title="Loading job types" description="Getting your project categories ready." compact />
        ) : jobTypes.length === 0 ? (
          <AvenizeState kind="first-use" title="No job types configured" description="Add job types to categorize your projects." action={{ label: 'Add Type', onClick: () => setShowNewForm(true) }} compact />
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {jobTypes.map((jt) => (
              <div key={jt.id} className={`p-4 flex items-center gap-3 ${!jt.is_active ? 'opacity-50' : ''}`}>
                <GripVertical size={16} className="text-[var(--av-text-secondary)]" />
                
                <div
                  className="w-4 h-4 rounded"
                  style={{ backgroundColor: jt.color }}
                />

                {editingId === jt.id ? (
                  <>
                    <input
                      type="text"
                      defaultValue={jt.label}
                      id={`edit-${jt.id}`}
                      className="flex-1 px-2 py-1 border border-[var(--av-border)] rounded text-sm"
                    />
                    <div className="flex gap-1">
                      {COLORS.map(c => (
                        <button
                          key={c.id}
                          onClick={() => {
                            const input = document.getElementById(`edit-${jt.id}`) as HTMLInputElement
                            updateJobType(jt.id, input.value, c.value)
                          }}
                          className={`w-5 h-5 rounded-full ${jt.color === c.value ? 'ring-2 ring-offset-1 ring-black' : ''}`}
                          style={{ backgroundColor: c.value }}
                        />
                      ))}
                    </div>
                    <button
                      onClick={() => setEditingId(null)}
                      className="p-1.5 hover:bg-[var(--av-surface-2)] rounded"
                    >
                      <X size={16} />
                    </button>
                  </>
                ) : (
                  <>
                    <span className="flex-1 font-medium">{jt.label}</span>
                    <span className="text-xs text-[var(--av-text)]">{jt.is_active ? 'Active' : 'Inactive'}</span>
                    <button
                      onClick={() => toggleActive(jt)}
                      className={`px-2 py-1 text-xs rounded ${jt.is_active ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'}`}
                    >
                      {jt.is_active ? 'Disable' : 'Enable'}
                    </button>
                    <button
                      onClick={() => setEditingId(jt.id)}
                      className="p-1.5 hover:bg-[var(--av-surface-2)] rounded text-[var(--av-text)]"
                    >
                      <Edit2 size={14} />
                    </button>
                    <button
                      onClick={() => deleteJobType(jt.id)}
                      className="p-1.5 hover:bg-[var(--av-danger-soft)] rounded text-red-400"
                    >
                      <Trash2 size={14} />
                    </button>
                  </>
                )}
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Info Box */}
      <div className="mt-6 p-4 bg-[var(--av-primary-soft)] rounded-xl">
        <p className="text-sm text-blue-800">
          <strong>Tip:</strong> Job types help categorize your projects. They appear in the Projects page filter and can be used to organize your work. Disabling a type won't delete existing projects using it.
        </p>
      </div>
    </div>
  )
}
