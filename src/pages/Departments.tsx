import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import {
  Building2, Users, Plus, X, Edit3, Trash2,
  Search
} from 'lucide-react'

type Team = {
  id: string
  business_id: string
  name: string
  code: string | null
  description: string | null
  head_id: string | null
  member_count: number
  created_at: string
}

export default function Departments() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'

  const [loading, setLoading] = useState(true)
  const [teams, setTeams] = useState<Team[]>([])
  const [search, setSearch] = useState('')
  const [showModal, setShowModal] = useState(false)
  const [editingTeam, setEditingTeam] = useState<Team | null>(null)
  const [saving, setSaving] = useState(false)

  const [formData, setFormData] = useState({
    name: '',
    code: '',
    description: '',
  })

  useEffect(() => {
    loadData()
  }, [staff?.business_id])

  async function loadData() {
    if (!staff?.business_id) {
      setLoading(false)
      return
    }

    setLoading(true)
    try {
      const { data, error } = await supabase
        .from('teams')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')

      if (error) throw error

      const { data: assignments, error: assignmentError } = await supabase
        .from('staff_assignments')
        .select('team_id')
        .eq('is_active', true)
      if (assignmentError) throw assignmentError

      const counts = new Map<string, number>()
      ;(assignments || []).forEach((assignment: { team_id: string | null }) => {
        if (assignment.team_id) counts.set(assignment.team_id, (counts.get(assignment.team_id) || 0) + 1)
      })
      setTeams((data || []).map((t: any) => ({ ...t, member_count: counts.get(t.id) || 0 })))
    } catch (error) {
      console.error('Failed to load teams:', error)
      showToast('Failed to load teams', 'error')
    } finally {
      setLoading(false)
    }
  }

  const openAddModal = () => {
    setEditingTeam(null)
    setFormData({ name: '', code: '', description: '' })
    setShowModal(true)
  }

  const openEditModal = (team: Team) => {
    setEditingTeam(team)
    setFormData({
      name: team.name,
      code: team.code || '',
      description: team.description || '',
    })
    setShowModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    await handleSave()
  }

  async function handleSave() {
    if (!isAdmin || !formData.name || !staff?.business_id) {
      showToast('Team name is required', 'error')
      return
    }

    setSaving(true)
    try {
      if (editingTeam) {
        const { error } = await supabase
          .from('teams')
          .update({
            name: formData.name,
            code: formData.code || null,
            description: formData.description || null,
          })
          .eq('id', editingTeam.id)
        if (error) throw error
        showToast('Team updated', 'success')
      } else {
        const { error } = await supabase
          .from('teams')
          .insert({
            business_id: staff.business_id,
            name: formData.name,
            code: formData.code || null,
            description: formData.description || null,
          })
        if (error) throw error
        showToast('Team created', 'success')
      }

      setShowModal(false)
      loadData()
    } catch (error) {
      console.error('Failed to save:', error)
      showToast('Failed to save team', 'error')
    } finally {
      setSaving(false)
    }
  }

  async function handleDelete(id: string) {
    if (!isAdmin) return
    if (!confirm('Archive this team? Active member assignments will be ended.')) return

    try {
      const today = new Date().toISOString().slice(0, 10)
      const { error: assignmentError } = await supabase
        .from('staff_assignments')
        .update({ is_active: false, end_date: today })
        .eq('team_id', id)
        .eq('is_active', true)
      if (assignmentError) throw assignmentError

      const { error } = await supabase.from('teams').update({ is_active: false }).eq('id', id)
      if (error) throw error
      showToast('Team archived', 'success')
      loadData()
    } catch (error) {
      console.error('Failed to archive team:', error)
      showToast('Failed to archive team', 'error')
    }
  }

  const filteredTeams = teams.filter(team =>
    team.name.toLowerCase().includes(search.toLowerCase()) ||
    team.code?.toLowerCase().includes(search.toLowerCase())
  )

  if (loading) {
    return (
      <div className="max-w-4xl">
        <h1 className="text-xl font-semibold text-black mb-6">Teams</h1>
        <div className="animate-pulse space-y-4">
          {[1, 2, 3].map(i => <div key={i} className="h-20 bg-white rounded-xl"></div>)}
        </div>
      </div>
    )
  }

  return (
    <div className="max-w-4xl">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-semibold text-black">Teams</h1>
          <p className="text-sm text-black mt-1">Organize your team into groups</p>
        </div>
        {isAdmin && <button
          onClick={openAddModal}
          className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-text)] text-white text-sm font-medium"
        >
          <Plus size={18} /> Add Team
        </button>}
      </div>

      {/* Search */}
      <div className="relative mb-6">
        <Search size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-black" />
        <input
          type="text"
          placeholder="Search teams..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="w-full pl-10 pr-4 py-2.5 rounded-xl border border-black/10 bg-white text-sm focus:outline-none focus:ring-2 focus:ring-black/10"
        />
      </div>

      {/* Teams List */}
      {filteredTeams.length === 0 ? (
        <div className="bg-white rounded-2xl p-8 border border-black/10 text-center">
          <Building2 size={48} className="mx-auto mb-4 text-black/50" />
          <h3 className="font-semibold mb-2">No teams yet</h3>
          <p className="text-sm text-black mb-4">Create teams to organize your workforce</p>
          {isAdmin && <button
            onClick={openAddModal}
            className="px-4 py-2 rounded-lg bg-[var(--av-text)] text-white text-sm font-medium"
          >
            Create Team
          </button>}
        </div>
      ) : (
        <div className="space-y-3">
          {filteredTeams.map(team => (
            <div key={team.id} className="bg-white rounded-2xl p-5 border border-black/10 hover:border-black/20 transition">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-4">
                  <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)] flex items-center justify-center text-white">
                    <Users size={24} />
                  </div>
                  <div>
                    <div className="flex items-center gap-2">
                      <h3 className="font-semibold text-black">{team.name}</h3>
                      {team.code && (
                        <span className="px-2 py-0.5 rounded bg-black/10 text-xs text-black">{team.code}</span>
                      )}
                    </div>
                    <p className="text-xs text-black/60 mt-0.5">{team.member_count} {team.member_count === 1 ? 'member' : 'members'}</p>
                    {team.description && (
                      <p className="text-sm text-black mt-0.5">{team.description}</p>
                    )}
                  </div>
                </div>
                {isAdmin && <div className="flex items-center gap-4">
                  <button
                    onClick={() => openEditModal(team)}
                    className="p-2 hover:bg-black/5 rounded-lg"
                    aria-label={`Edit ${team.name}`}
                  >
                    <Edit3 size={18} className="text-black" />
                  </button>
                  <button
                    onClick={() => handleDelete(team.id)}
                    className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg"
                    aria-label={`Archive ${team.name}`}
                  >
                    <Trash2 size={18} className="text-red-400" />
                  </button>
                </div>}
              </div>
            </div>
          ))}
        </div>
      )}

      {/* Modal */}
      <AvenizeOverlay
        open={showModal}
        onOpenChange={(open) => { if (!open) setShowModal(false) }}
        kind="modal"
        side="center"
        ariaLabel={editingTeam ? 'Edit team' : 'Add team'}
      >
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">
              {editingTeam ? 'Edit Team' : 'Add Team'}
            </h2>
            <button
              type="button"
              onClick={() => setShowModal(false)}
              aria-label="Close"
              className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <X size={18} />
            </button>
          </div>

          <form onSubmit={handleSubmit} className="flex min-h-0 flex-1 flex-col">
            <div className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
              <div>
                <label htmlFor="dept-team-name" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Team name *</label>
                <input
                  id="dept-team-name"
                  type="text"
                  value={formData.name}
                  onChange={(e) => setFormData({ ...formData, name: e.target.value })}
                  placeholder="e.g., Sales, Engineering, Marketing"
                  autoFocus
                  required
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-2.5 text-sm"
                />
              </div>
              <div>
                <label htmlFor="dept-team-code" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Code (optional)</label>
                <input
                  id="dept-team-code"
                  type="text"
                  value={formData.code}
                  onChange={(e) => setFormData({ ...formData, code: e.target.value })}
                  placeholder="e.g., SAL, ENG, MKT"
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-2.5 text-sm"
                />
              </div>
              <div>
                <label htmlFor="dept-team-desc" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Description</label>
                <textarea
                  id="dept-team-desc"
                  value={formData.description}
                  onChange={(e) => setFormData({ ...formData, description: e.target.value })}
                  placeholder="Brief description of the team..."
                  rows={3}
                  className="w-full resize-none rounded-xl border border-[var(--av-border-strong)] px-4 py-2.5 text-sm"
                />
              </div>
            </div>
            <div className="px-6 pb-5">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setShowModal(false), disabled: saving }}
                primary={{ label: editingTeam ? 'Save Changes' : 'Create Team', type: 'submit', loading: saving }}
              />
            </div>
          </form>
        </div>
      </AvenizeOverlay>
    </div>
  )
}
