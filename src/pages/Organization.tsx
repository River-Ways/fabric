import { AvenizeState } from '../components/AvenizeState'
import { useState, useEffect, useId } from 'react'
import { useSearchParams } from 'react-router-dom'
import {
  Building2, Users, Plus, Edit2, Trash2, ChevronRight,
  ChevronDown, User, RefreshCw, X,
  Crown, Landmark, Globe2, ShieldCheck
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import GovernanceSection from '../components/GovernanceSection'
import GlobalStructureSection from '../components/GlobalStructureSection'
import PrivacyRetentionSection from '../components/PrivacyRetentionSection'

interface Department {
  id: string
  name: string
  code: string
  parent_id: string | null
  head_id: string | null
  color: string
  description: string
  staff?: any[]
  teams?: Team[]
}

interface Team {
  id: string
  name: string
  code: string
  department_id: string | null
  lead_id: string | null
  color: string
  staff?: any[]
}

export default function OrganizationPage() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const [searchParams, setSearchParams] = useSearchParams()
  const rawTab = searchParams.get('tab')
  const tab = rawTab === 'governance' || rawTab === 'global' || rawTab === 'privacy' ? rawTab : 'structure'
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const [departments, setDepartments] = useState<Department[]>([])
  const [teams, setTeams] = useState<Team[]>([])
  const [loading, setLoading] = useState(true)
  const [expandedDepts, setExpandedDepts] = useState<Set<string>>(new Set())
  const [showModal, setShowModal] = useState<'dept' | 'team' | null>(null)
  const [editingItem, setEditingItem] = useState<any>(null)
  const [teamMemberModal, setTeamMemberModal] = useState<Team | null>(null)
  const [directoryStaff, setDirectoryStaff] = useState<any[]>([])

  useEffect(() => {
    loadData()
  }, [staff?.business_id])

  async function loadData() {
    if (!staff?.business_id) return
    setLoading(true)

    try {
      // Load departments
      const { data: depts } = await supabase
        .from('departments')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')

      // Load teams
      const { data: tm } = await supabase
        .from('teams')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')

      // Load staff assignments with staff details
      const { data: assignments, error: assignmentError } = await supabase
        .from('staff_assignments')
        .select('*, staff:staff!inner(id, business_id, full_name, name, email, avatar_url)')
        .eq('is_active', true)
        .eq('staff.business_id', staff.business_id)
      if (assignmentError) throw assignmentError

      const { data: directory, error: directoryError } = await supabase
        .from('staff')
        .select('id, full_name, name, email, avatar_url')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')
      if (directoryError) throw directoryError
      setDirectoryStaff(directory ?? [])

      // Group staff by department and team
      const staffByDept: Record<string, any[]> = {}
      const staffByTeam: Record<string, any[]> = {}

      assignments?.forEach(a => {
        if (a.department_id) {
          if (!staffByDept[a.department_id]) staffByDept[a.department_id] = []
          staffByDept[a.department_id].push(a.staff)
        }
        if (a.team_id) {
          if (!staffByTeam[a.team_id]) staffByTeam[a.team_id] = []
          staffByTeam[a.team_id].push(a.staff)
        }
      })

      // Use staff_assignments as the canonical team-membership join model.
      const teamsWithStaff = (tm || []).map(t => ({
        ...t,
        staff: staffByTeam[t.id] || [],
      }))

      const deptsWithStaff = depts?.map(d => ({
        ...d,
        staff: staffByDept[d.id] || [],
        teams: teamsWithStaff.filter(t => t.department_id === d.id),
      })) || []

      setDepartments(deptsWithStaff)
      setTeams(teamsWithStaff)
      setTeamMemberModal(current => current ? (teamsWithStaff.find(t => t.id === current.id) || current) : null)
    } catch (e) {
      console.error('Failed to load org data:', e)
    } finally {
      setLoading(false)
    }
  }

  function toggleDept(id: string) {
    const newExpanded = new Set(expandedDepts)
    if (newExpanded.has(id)) {
      newExpanded.delete(id)
    } else {
      newExpanded.add(id)
    }
    setExpandedDepts(newExpanded)
  }

  async function handleSaveDept(data: Partial<Department>) {
    if (!staff?.business_id) return

    try {
      if (editingItem) {
        const { error } = await supabase.from('departments').update(data).eq('id', editingItem.id)
        if (error) throw error
      } else {
        const { error } = await supabase.from('departments').insert({
          ...data,
          business_id: staff.business_id
        })
        if (error) throw error
      }
      setShowModal(null)
      setEditingItem(null)
      loadData()
    } catch (e) {
      showToast('Failed to save department: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  async function handleSaveTeam(data: Partial<Team>) {
    if (!staff?.business_id) return

    try {
      if (editingItem) {
        const { error } = await supabase.from('teams').update(data).eq('id', editingItem.id)
        if (error) throw error
      } else {
        const { error } = await supabase.from('teams').insert({
          ...data,
          business_id: staff.business_id
        })
        if (error) throw error
      }
      setShowModal(null)
      setEditingItem(null)
      loadData()
    } catch (e) {
      showToast('Failed to save team: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  async function handleAddTeamMember(team: Team, staffId: string) {
    if (!isAdmin || !staffId) return
    try {
      const { data: existing, error: lookupError } = await supabase
        .from('staff_assignments')
        .select('id')
        .eq('staff_id', staffId)
        .eq('team_id', team.id)
        .order('created_at', { ascending: false })
        .limit(1)
        .maybeSingle()
      if (lookupError) throw lookupError

      const result = existing
        ? await supabase.from('staff_assignments').update({
            department_id: team.department_id || null,
            is_active: true,
            end_date: null,
            start_date: new Date().toISOString().slice(0, 10),
          }).eq('id', existing.id)
        : await supabase.from('staff_assignments').insert({
            staff_id: staffId,
            department_id: team.department_id || null,
            team_id: team.id,
            role_in_dept: 'member',
            start_date: new Date().toISOString().slice(0, 10),
            is_primary: false,
            is_active: true,
          })
      if (result.error) throw result.error
      showToast('Team member added', 'success')
      await loadData()
    } catch (e) {
      showToast('Failed to add team member: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  async function handleRemoveTeamMember(team: Team, staffId: string) {
    if (!isAdmin) return
    try {
      const { error } = await supabase
        .from('staff_assignments')
        .update({ is_active: false, end_date: new Date().toISOString().slice(0, 10) })
        .eq('staff_id', staffId)
        .eq('team_id', team.id)
        .eq('is_active', true)
      if (error) throw error
      showToast('Team member removed', 'success')
      await loadData()
    } catch (e) {
      showToast('Failed to remove team member: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  async function handleDelete(type: 'dept' | 'team', id: string) {
    if (!confirm('Archive this ' + type + '? Active team assignments will be ended.')) return

    try {
      const today = new Date().toISOString().slice(0, 10)
      if (type === 'team') {
        const { error: assignmentError } = await supabase
          .from('staff_assignments')
          .update({ is_active: false, end_date: today })
          .eq('team_id', id)
          .eq('is_active', true)
        if (assignmentError) throw assignmentError
      } else {
        const { data: childTeams, error: teamLookupError } = await supabase
          .from('teams')
          .select('id')
          .eq('department_id', id)
        if (teamLookupError) throw teamLookupError
        const teamIds = (childTeams || []).map(team => team.id)
        if (teamIds.length) {
          const { error: teamAssignmentsError } = await supabase
            .from('staff_assignments')
            .update({ is_active: false, end_date: today })
            .in('team_id', teamIds)
            .eq('is_active', true)
          if (teamAssignmentsError) throw teamAssignmentsError
          const { error: teamArchiveError } = await supabase
            .from('teams')
            .update({ is_active: false })
            .in('id', teamIds)
          if (teamArchiveError) throw teamArchiveError
        }
        const { error: departmentAssignmentsError } = await supabase
          .from('staff_assignments')
          .update({ is_active: false, end_date: today })
          .eq('department_id', id)
          .eq('is_active', true)
        if (departmentAssignmentsError) throw departmentAssignmentsError
      }

      const table = type === 'dept' ? 'departments' : 'teams'
      const { error } = await supabase.from(table).update({ is_active: false }).eq('id', id)
      if (error) throw error
      await loadData()
      showToast(type === 'dept' ? 'Department archived' : 'Team archived', 'success')
    } catch (e) {
      showToast('Failed to archive: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  const colors = ['#111111', '#3F3F46', '#71717A', '#845400', '#157342', '#3F3F46', '#111111', '#B3261E']

  return (
    <div className="max-w-6xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <Building2 size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Organization</h1>
            <p className="text-sm text-black">Structure, governance, and the people layer</p>
          </div>
        </div>
        {isAdmin && tab === 'structure' && (
          <div className="flex gap-2">
            <button
              onClick={() => { setEditingItem(null); setShowModal('dept') }}
              className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
            >
              <Plus size={16} />
              Add Department
            </button>
            <button
              onClick={() => { setEditingItem(null); setShowModal('team') }}
              className="flex items-center gap-2 px-4 py-2 rounded-lg border border-black/10 text-sm"
            >
              <Users size={16} />
              Add Team
            </button>
          </div>
        )}
      </div>

      {/* Tabs: Structure = organogram (departments/teams). Governance = the
          Board, committees, resolutions, cascade — structure, not a module. */}
      <div className="flex gap-1 mb-6">
        {([['structure', 'Structure', Building2], ['global', 'Global Structure', Globe2], ['governance', 'Governance & Board', Landmark], ...(isAdmin ? [['privacy', 'Privacy & Retention', ShieldCheck] as const] : [])] as const).map(([key, label, Icon]) => (
          <button
            key={key}
            onClick={() => setSearchParams(key === 'structure' ? {} : { tab: key })}
            className="flex items-center gap-2 px-4 py-2 rounded-lg text-sm"
            style={{
              background: tab === key ? 'var(--av-primary-soft)' : 'transparent',
              color: tab === key ? 'var(--av-primary)' : 'var(--av-text-muted)',
              fontWeight: tab === key ? 600 : 400,
            }}
          >
            <Icon size={15} /> {label}
          </button>
        ))}
      </div>

      {tab === 'governance' ? (
        <GovernanceSection />
      ) : tab === 'global' ? (
        <GlobalStructureSection />
      ) : tab === 'privacy' ? (
        <PrivacyRetentionSection />
      ) : (
      <>
      {/* Governance organogram anchor: the Board sits ABOVE departments. */}
      <button
        onClick={() => setSearchParams({ tab: 'governance' })}
        className="w-full mb-6 rounded-xl p-4 flex items-center gap-3 text-left hover:shadow-sm transition-shadow"
        style={{ background: 'var(--av-surface)', border: '1px solid var(--av-border)' }}
      >
        <div className="w-9 h-9 rounded-lg flex items-center justify-center text-white" style={{ background: 'var(--av-primary)' }}>
          <Landmark size={17} />
        </div>
        <div className="flex-1">
          <p className="text-sm font-semibold" style={{ color: 'var(--av-text)' }}>Board of Directors</p>
          <p className="text-xs" style={{ color: 'var(--av-text-muted)' }}>
            The top of the organogram — board, committees, resolutions, and the objective cascade live in Governance.
          </p>
        </div>
        <ChevronRight size={16} style={{ color: 'var(--av-text-muted)' }} />
      </button>

      {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <StatCard title="Departments" value={departments.length} icon={<Building2 size={18} />} color="bg-[var(--av-primary-subtle)]0" />
        <StatCard title="Teams" value={teams.length} icon={<Users size={18} />} color="bg-emerald-500" />
        <StatCard 
          title="Total Staff" 
          value={departments.reduce((sum, d) => sum + (d.staff?.length || 0), 0)} 
          icon={<User size={18} />} 
          color="bg-[var(--av-primary-soft)]" 
        />
        <StatCard title="Managers" value={departments.filter(d => d.head_id).length} icon={<Crown size={18} />} color="bg-[var(--av-warning-soft)]" />
      </div>

      {/* Organization Tree */}
      <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
        <div className="p-4 border-b border-black/[0.06]">
          <h2 className="font-semibold">Organization Structure</h2>
        </div>

        {loading ? (
          <AvenizeState kind="loading" title="Loading organization" description="Getting your people and structure ready." />
        ) : departments.length === 0 ? (
          <AvenizeState kind="first-use" title="No departments yet" description="Create your first department to start shaping the organization." action={isAdmin ? { label: 'Add Department', onClick: () => { setEditingItem(null); setShowModal('dept') } } : undefined} />
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {departments.map(dept => (
              <DepartmentRow
                key={dept.id}
                department={dept}
                isExpanded={expandedDepts.has(dept.id)}
                onToggle={() => toggleDept(dept.id)}
                onEdit={() => { setEditingItem(dept); setShowModal('dept') }}
                onDelete={() => handleDelete('dept', dept.id)}
                onEditTeam={(team) => { setEditingItem(team); setShowModal('team') }}
                onDeleteTeam={(id) => handleDelete('team', id)}
                onManageTeamMembers={(team) => setTeamMemberModal(team)}
                isAdmin={isAdmin}
              />
            ))}
          </div>
        )}
      </div>

      {/* Add/Edit Department Modal */}
      {showModal === 'dept' && (
        <OrgModal
          type="department"
          data={editingItem}
          onSave={handleSaveDept}
          onClose={() => { setShowModal(null); setEditingItem(null) }}
          colors={colors}
          departments={departments}
        />
      )}

      {teamMemberModal && (
        <TeamMembersModal
          team={teamMemberModal}
          allStaff={directoryStaff}
          onAdd={(staffId) => handleAddTeamMember(teamMemberModal, staffId)}
          onRemove={(staffId) => handleRemoveTeamMember(teamMemberModal, staffId)}
          onClose={() => setTeamMemberModal(null)}
        />
      )}

      {/* Add/Edit Team Modal */}
      {showModal === 'team' && (
        <OrgModal
          type="team"
          data={editingItem}
          onSave={handleSaveTeam}
          onClose={() => { setShowModal(null); setEditingItem(null) }}
          colors={colors}
          departments={departments}
        />
      )}
      </>
      )}
    </div>
  )
}

function StatCard({ title, value, icon, color }: any) {
  return (
    <div className="bg-white rounded-xl border border-black/[0.06] p-4">
      <div className={`w-10 h-10 rounded-lg ${color} flex items-center justify-center text-white mb-3`}>
        {icon}
      </div>
      <div className="text-2xl font-bold">{value}</div>
      <div className="text-sm text-black">{title}</div>
    </div>
  )
}

function DepartmentRow({ 
  department, isExpanded, onToggle, onEdit, onDelete, onEditTeam, onDeleteTeam, onManageTeamMembers, isAdmin 
}: { 
  department: Department
  isExpanded: boolean
  onToggle: () => void
  onEdit: () => void
  onDelete: () => void
  onEditTeam: (team: Team) => void
  onDeleteTeam: (id: string) => void
  onManageTeamMembers: (team: Team) => void
  isAdmin: boolean
}) {
  const teamCount = department.teams?.length || 0
  const staffCount = department.staff?.length || 0

  return (
    <div>
      <div className="flex items-center gap-4 p-4 hover:bg-black/10">
        {/* Expand Button */}
        <button onClick={onToggle} className="p-1 hover:bg-black/10 rounded">
          {isExpanded ? <ChevronDown size={18} /> : <ChevronRight size={18} />}
        </button>

        {/* Color Dot */}
        <div 
          className="w-4 h-4 rounded-full shrink-0" 
          style={{ backgroundColor: department.color || '#111111' }} 
        />

        {/* Icon */}
        <div className="w-10 h-10 rounded-lg bg-[var(--av-primary-subtle)] flex items-center justify-center shrink-0">
          <Building2 size={18} className="text-[var(--av-text)]" />
        </div>

        {/* Info */}
        <div className="flex-1 min-w-0">
          <div className="font-medium">{department.name}</div>
          <div className="flex items-center gap-2 text-sm text-black">
            <span>{department.code}</span>
            {department.head_id && <span>• Manager assigned</span>}
          </div>
        </div>

        {/* Stats */}
        <div className="hidden md:flex items-center gap-6 text-sm">
          <div className="text-center">
            <div className="font-medium">{teamCount}</div>
            <div className="text-black">Teams</div>
          </div>
          <div className="text-center">
            <div className="font-medium">{staffCount}</div>
            <div className="text-black">Staff</div>
          </div>
        </div>

        {/* Actions */}
        {isAdmin && (
          <div className="flex items-center gap-1">
            <button onClick={onEdit} className="p-2 hover:bg-black/10 rounded-lg">
              <Edit2 size={16} className="text-black" />
            </button>
            <button onClick={onDelete} className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg">
              <Trash2 size={16} className="text-[var(--av-danger)]" />
            </button>
          </div>
        )}
      </div>

      {/* Expanded: Teams */}
      {isExpanded && department.teams && department.teams.length > 0 && (
        <div className="pl-16 pr-4 pb-4 bg-black/[0.02]">
          <div className="space-y-2">
            {department.teams.map(team => (
              <TeamRow
                key={team.id}
                team={team}
                onEdit={() => onEditTeam(team)}
                onDelete={() => onDeleteTeam(team.id)}
                onManageMembers={() => onManageTeamMembers(team)}
                isAdmin={isAdmin}
              />
            ))}
          </div>
        </div>
      )}
    </div>
  )
}

function TeamRow({ team, onEdit, onDelete, onManageMembers, isAdmin }: { team: Team; onEdit: () => void; onDelete: () => void; onManageMembers: () => void; isAdmin: boolean }) {
  const members = team.staff || []
  const memberNames = members.map((member: any) => member.full_name || member.name || 'Team member').join(', ')
  return (
    <div className="flex items-center gap-3 p-3 bg-white rounded-lg border border-black/[0.06]">
      <div className="w-3 h-3 rounded-full" style={{ backgroundColor: team.color || '#10B981' }} />
      <Users size={16} className="text-emerald-500" />
      <div className="flex-1 min-w-0">
        <div className="font-medium text-sm">{team.name}</div>
        <div className="text-xs text-black/60 truncate" title={memberNames}>
          {members.length} {members.length === 1 ? 'member' : 'members'}{members.length ? ' · ' + memberNames : ' · No members assigned'}
        </div>
      </div>
      {team.code && <span className="text-xs text-black">{team.code}</span>}
      {isAdmin && (
        <div className="flex items-center gap-1">
          <button onClick={onManageMembers} className="px-2 py-1 text-xs rounded border border-black/10 hover:bg-black/5">
            Manage members
          </button>
          <button onClick={onEdit} aria-label={'Edit ' + team.name} className="p-1 hover:bg-black/10 rounded">
            <Edit2 size={14} className="text-black" />
          </button>
          <button onClick={onDelete} aria-label={'Archive ' + team.name} className="p-1 hover:bg-[var(--av-danger-soft)] rounded">
            <Trash2 size={14} className="text-red-400" />
          </button>
        </div>
      )}
    </div>
  )
}


function TeamMembersModal({
  team, allStaff, onAdd, onRemove, onClose,
}: {
  team: Team
  allStaff: any[]
  onAdd: (staffId: string) => Promise<void>
  onRemove: (staffId: string) => Promise<void>
  onClose: () => void
}) {
  const [selectedStaffId, setSelectedStaffId] = useState('')
  const assignedIds = new Set((team.staff || []).map((member: any) => member.id))
  const available = allStaff.filter(member => !assignedIds.has(member.id))

  return (
    <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel={'Manage ' + team.name + ' members'}>
      <div className="av-modal-panel flex w-full flex-col">
        <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
          <div>
            <h2 className="text-lg font-semibold text-[var(--av-text)]">Manage {team.name}</h2>
            <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Add or remove active members of this team.</p>
          </div>
          <button type="button" onClick={onClose} aria-label="Close team members" className="min-h-[44px] min-w-[44px] rounded-lg hover:bg-[var(--av-surface-2)]">
            <X size={18} />
          </button>
        </div>
        <div className="space-y-5 overflow-y-auto px-6 py-5">
          <div className="flex flex-col gap-2 sm:flex-row">
            <select value={selectedStaffId} onChange={event => setSelectedStaffId(event.target.value)} className="min-h-[44px] flex-1 rounded-xl border border-[var(--av-border-strong)] px-3">
              <option value="">Choose a colleague</option>
              {available.map(member => <option key={member.id} value={member.id}>{member.full_name || member.name || member.email}</option>)}
            </select>
            <button type="button" disabled={!selectedStaffId} onClick={async () => { await onAdd(selectedStaffId); setSelectedStaffId('') }} className="min-h-[44px] rounded-xl bg-[var(--av-primary)] px-4 text-sm font-semibold text-white disabled:opacity-50">
              Add member
            </button>
          </div>
          <div className="space-y-2">
            <h3 className="text-sm font-semibold">Current members ({team.staff?.length || 0})</h3>
            {(team.staff || []).length === 0 ? <p className="text-sm text-[var(--av-text-secondary)]">No members assigned yet.</p> : (team.staff || []).map((member: any) => (
              <div key={member.id} className="flex items-center justify-between gap-3 rounded-xl border border-[var(--av-border)] p-3">
                <div className="min-w-0">
                  <p className="truncate text-sm font-medium">{member.full_name || member.name || 'Team member'}</p>
                  {member.email && <p className="truncate text-xs text-[var(--av-text-secondary)]">{member.email}</p>}
                </div>
                <button type="button" onClick={() => onRemove(member.id)} className="min-h-[40px] rounded-lg px-3 text-sm text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)]">
                  Remove
                </button>
              </div>
            ))}
          </div>
        </div>
      </div>
    </AvenizeOverlay>
  )
}

function OrgModal({
  type, data, onSave, onClose, colors, departments
}: {
  type: 'department' | 'team'
  data: any
  onSave: (d: any) => Promise<void> | void
  onClose: () => void
  colors: string[]
  departments: Department[]
}) {
  const [form, setForm] = useState({
    name: data?.name || '',
    code: data?.code || '',
    color: data?.color || colors[0],
    parent_id: data?.parent_id || '',
    description: data?.description || '',
    department_id: data?.department_id || '',
  })
  const [saving, setSaving] = useState(false)
  const uid = useId()

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (saving) return
    setSaving(true)
    try {
      const payload = type === 'department'
        ? { name: form.name, code: form.code, color: form.color, parent_id: form.parent_id || null, description: form.description }
        : { name: form.name, code: form.code, color: form.color, department_id: form.department_id || null }
      // onSave owns the failure path (it keeps the dialog open and toasts), so
      // the action only holds its busy state until the promise settles.
      await onSave(payload)
    } finally {
      setSaving(false)
    }
  }

  const label = type === 'department' ? 'Department' : 'Team'

  return (
    <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel={`${data ? 'Edit' : 'Add'} ${label}`}>
      {/* Header / body / footer. Only the body scrolls, so the primary action
          stays reachable no matter how much content the form carries. */}
      <div className="av-modal-panel flex w-full flex-col">
        <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
          <div className="min-w-0">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">
              {data ? 'Edit' : 'Add'} {label}
            </h2>
            <p className="mt-0.5 text-sm text-[var(--av-text-secondary)]">
              {type === 'department'
                ? 'Departments group your teams and people.'
                : 'Teams sit inside a department.'}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label={`Close ${data ? 'edit' : 'add'} ${label.toLowerCase()}`}
            className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
          >
            <X size={18} />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="flex min-h-0 flex-1 flex-col">
          <div className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
            <div>
              <label htmlFor={`${uid}-name`} className="mb-2 block text-sm font-medium text-[var(--av-text)]">Name</label>
              <input
                id={`${uid}-name`}
                type="text"
                value={form.name}
                onChange={e => setForm({ ...form, name: e.target.value })}
                className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                placeholder={`Enter ${type} name`}
                autoFocus
                required
              />
            </div>
            <div>
              <label htmlFor={`${uid}-code`} className="mb-2 block text-sm font-medium text-[var(--av-text)]">Code</label>
              <input
                id={`${uid}-code`}
                type="text"
                value={form.code}
                onChange={e => setForm({ ...form, code: e.target.value.toUpperCase() })}
                className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                placeholder={`e.g., ${type === 'department' ? 'HR' : 'TEAM-A'}`}
              />
            </div>
            <fieldset>
              <legend className="mb-2 block text-sm font-medium text-[var(--av-text)]">Colour</legend>
              <div className="flex flex-wrap gap-2">
                {colors.map(c => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setForm({ ...form, color: c })}
                    aria-label={`Use colour ${c}`}
                    aria-pressed={form.color === c}
                    className={`h-11 w-11 rounded-full border border-[var(--av-border)] ${form.color === c ? 'ring-2 ring-[var(--av-primary)] ring-offset-2' : ''}`}
                    style={{ backgroundColor: c }}
                  />
                ))}
              </div>
            </fieldset>
            {type === 'department' && (
              <div>
                <label htmlFor={`${uid}-parent`} className="mb-2 block text-sm font-medium text-[var(--av-text)]">Parent department</label>
                <select
                  id={`${uid}-parent`}
                  value={form.parent_id}
                  onChange={e => setForm({ ...form, parent_id: e.target.value })}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                >
                  <option value="">None (top level)</option>
                  {departments.filter(d => d.id !== data?.id).map(d => (
                    <option key={d.id} value={d.id}>{d.name}</option>
                  ))}
                </select>
              </div>
            )}
            {type === 'team' && (
              <div>
                <label htmlFor={`${uid}-dept`} className="mb-2 block text-sm font-medium text-[var(--av-text)]">Department</label>
                <select
                  id={`${uid}-dept`}
                  value={form.department_id}
                  onChange={e => setForm({ ...form, department_id: e.target.value })}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  required
                >
                  <option value="">Select department</option>
                  {departments.map(d => (
                    <option key={d.id} value={d.id}>{d.name}</option>
                  ))}
                </select>
              </div>
            )}
            {type === 'department' && (
              <div>
                <label htmlFor={`${uid}-desc`} className="mb-2 block text-sm font-medium text-[var(--av-text)]">Description</label>
                <textarea
                  id={`${uid}-desc`}
                  value={form.description}
                  onChange={e => setForm({ ...form, description: e.target.value })}
                  className="w-full resize-none rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  rows={3}
                />
              </div>
            )}
          </div>

          <div className="px-6 pb-5">
            <AvenizeActionFooter
              secondary={{ label: 'Cancel', onClick: onClose, disabled: saving }}
              primary={{ label: data ? 'Update' : 'Create', type: 'submit', loading: saving }}
            />
          </div>
        </form>
      </div>
    </AvenizeOverlay>
  )
}
