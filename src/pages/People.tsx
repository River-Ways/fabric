import { formatDate } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useEffect, useRef, useState } from 'react'
import { Plus, Users, Search, Mail, UserCog, UserMinus, X, Check, Copy, Clock, Trash2, Upload } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { STAFF_DIRECTORY_COLUMNS } from '../lib/staffColumns'
import { useAuth, MEMBER_KIND_CONFIG, memberKindLabel, type MemberKind } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import { useTeamLimit } from '../lib/useEntitlement'
import FeatureSuggestions from '../components/FeatureSuggestions'
import { createInvite, revokeInvite, fetchPendingInvites, setMemberKind, type PendingInvite } from '../lib/businessOS'
import AvenizeState from '../components/AvenizeState'
import EmptyState from '../components/EmptyState'
import { Avatar } from '../components/ImageComponents'

const INVITABLE_KINDS: MemberKind[] = ['staff', 'consultant', 'vendor', 'expert', 'partner']

type FunctionalRole = {
  id: string
  name: string
  description?: string
}

type TeamMember = {
  id: string
  business_id: string
  name: string
  email: string
  phone?: string
  role: string
  member_kind?: string
  department?: string
  avatar_url?: string
  joined_at?: string
  created_at?: string
  functional_roles?: string[] // Array of role IDs
  is_active?: boolean
  deactivated_at?: string
  deactivation_reason?: string
}

export default function People() {
  const { canManageStaff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const businessId = activeBusinessId ?? null
  const activeBusinessRef = useRef(businessId)
  activeBusinessRef.current = businessId
  const loadRequestId = useRef(0)
  const { showToast } = useToast()
  const { canAddMember: canAddTeamMember, currentCount: teamCount, limit: teamLimit, loading: teamLimitLoading, error: teamLimitError } = useTeamLimit()
  const [members, setMembers] = useState<TeamMember[]>([])
  const [functionalRoles, setFunctionalRoles] = useState<FunctionalRole[]>([])
  const [search, setSearch] = useState('')
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const [showInvite, setShowInvite] = useState(false)
  const [inviteEmail, setInviteEmail] = useState('')
  const [inviteRole, setInviteRole] = useState('staff')
  const [inviteKind, setInviteKind] = useState<MemberKind>('staff')
  const [kindFilter, setKindFilter] = useState<'all' | MemberKind>('all')
  const [sendingInvite, setSendingInvite] = useState(false)
  const [lastInviteUrl, setLastInviteUrl] = useState<string | null>(null)
  const [pendingInvites, setPendingInvites] = useState<PendingInvite[]>([])
  const [showBulk, setShowBulk] = useState(false)
  const [bulkEmails, setBulkEmails] = useState('')
  const [bulkRole, setBulkRole] = useState('staff')
  const [bulkResults, setBulkResults] = useState<{ email: string; ok: boolean; url?: string }[]>([])
  const [sendingBulk, setSendingBulk] = useState(false)
  const [editingRoles, setEditingRoles] = useState<string | null>(null)
  const [selectedRoles, setSelectedRoles] = useState<string[]>([])
  const [showOffboard, setShowOffboard] = useState<TeamMember | null>(null)
  const [offboardSuccessor, setOffboardSuccessor] = useState('')
  const [offboardReason, setOffboardReason] = useState('')
  const [offboarding, setOffboarding] = useState(false)
  const [reactivating, setReactivating] = useState<string | null>(null)

  useEffect(() => {
    setMembers([])
    setFunctionalRoles([])
    setPendingInvites([])
    setSearch('')
    setShowInvite(false)
    setShowBulk(false)
    setLastInviteUrl(null)
    setEditingRoles(null)
    setSelectedRoles([])
    setShowOffboard(null)
    setSendingInvite(false)
    setSendingBulk(false)
    setSaving(false)
    setOffboarding(false)
    setReactivating(null)
    setLoading(Boolean(businessId))
    if (!businessId) {
      setLoadError('Choose a business workspace to manage people and invitations.')
      return
    }
    setLoadError(null)
    void loadData(businessId)
    void loadPendingInvites(businessId)
  }, [businessId])

  const loadPendingInvites = async (targetBusinessId: string) => {
    const invites = await fetchPendingInvites(targetBusinessId)
    if (activeBusinessRef.current === targetBusinessId) setPendingInvites(invites)
  }

  const loadData = async (targetBusinessId: string) => {
    const requestId = ++loadRequestId.current
    setLoading(true)
    setLoadError(null)
    try {
      // Load staff members
      const { data: staffData, error: staffError } = await supabase
        .from('staff')
        .select(STAFF_DIRECTORY_COLUMNS)
        .eq('business_id', targetBusinessId)
        .order('created_at', { ascending: false })
        .limit(50)

      if (staffError) throw staffError

      // Load functional roles
      const { data: rolesData, error: rolesError } = await supabase
        .from('functional_roles')
        .select('id, name, description')
        .eq('business_id', targetBusinessId)
        .order('name')

      if (rolesError) throw rolesError
      if (requestId !== loadRequestId.current || activeBusinessRef.current !== targetBusinessId) return
      if (rolesData) {
        setFunctionalRoles(rolesData)
      }

      // Load staff-functional-role mappings
      let memberRoleMap: Record<string, string[]> = {}
      if (staffData && staffData.length > 0 && rolesData) {
        const { data: roleMappings, error: mappingsError } = await supabase
          .from('staff_functional_roles')
          .select('staff_id, functional_role_id')
          .in('staff_id', staffData.map(s => s.id))
        if (mappingsError) throw mappingsError

        if (roleMappings) {
          memberRoleMap = roleMappings.reduce((acc, mapping) => {
            if (!acc[mapping.staff_id]) acc[mapping.staff_id] = []
            acc[mapping.staff_id].push(mapping.functional_role_id)
            return acc
          }, {} as Record<string, string[]>)
        }
      }

      if (requestId !== loadRequestId.current || activeBusinessRef.current !== targetBusinessId) return
      if (staffData && staffData.length > 0) {
        setMembers(staffData.map(s => ({
          ...s,
          functional_roles: memberRoleMap[s.id] || []
        })) as TeamMember[])
      } else {
        setMembers([])
      }
    } catch (err) {
      if (requestId !== loadRequestId.current || activeBusinessRef.current !== targetBusinessId) return
      console.error('Failed to load people:', err)
      setLoadError(err instanceof Error ? err.message : 'We could not load your people directory.')
      setMembers([])
    }
    if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) setLoading(false)
  }

  const filteredMembers = members.filter(m => {
    if (kindFilter !== 'all' && (m.member_kind || 'staff') !== kindFilter) return false
    return (
      m.name.toLowerCase().includes(search.toLowerCase()) ||
      m.email.toLowerCase().includes(search.toLowerCase()) ||
      (m.department && m.department.toLowerCase().includes(search.toLowerCase()))
    )
  })

  
  const isAdmin = canManageStaff

  if (loading) return <AvenizeState kind="loading" title="Preparing your people" description="Loading your team, roles and invitations." />
  if (loadError) return <AvenizeState kind="error" title="Your people directory is unavailable" description={loadError} action={{ label: 'Try again', onClick: () => window.location.reload() }} />

  const sendInvite = async () => {
    if (!businessId || !inviteEmail) return
    setSendingInvite(true)
    setLastInviteUrl(null)
    try {
      const result = await createInvite(inviteEmail, inviteRole, businessId, inviteKind)
      if (activeBusinessRef.current !== businessId) return
      if (!result) {
        showToast('Could not send invite. Check the email and try again.', 'error')
        return
      }
      if (!result.seatAvailable) {
        showToast('Seat limit reached for your plan. Upgrade to add more members.', 'error')
        return
      }
      const fullUrl = `${window.location.origin}${result.joinUrl}`
      setLastInviteUrl(fullUrl)
      await navigator.clipboard?.writeText(fullUrl).catch(() => {})
      showToast(`Invite link ready — copied to clipboard. Send it to ${inviteEmail}.`, 'success')
      await loadPendingInvites(businessId)
      setInviteEmail('')
      setInviteRole('staff')
      setInviteKind('staff')
    } catch (err) {
      const msg = (err as any)?.message || 'Could not send invite.'
      showToast(msg.includes('pending') ? 'A pending invite already exists for this email.' : msg, 'error')
    } finally {
      setSendingInvite(false)
    }
  }

  const handleRevokeInvite = async (inviteId: string) => {
    if (!businessId || !pendingInvites.some(invite => invite.id === inviteId)) return
    const requestBusinessId = businessId
    const ok = await revokeInvite(inviteId)
    if (activeBusinessRef.current !== requestBusinessId) return
    if (ok) {
      showToast('Invite revoked.', 'success')
      await loadPendingInvites(requestBusinessId)
    } else {
      showToast('Could not revoke invite.', 'error')
    }
  }

  const sendBulkInvites = async () => {
    const emails = bulkEmails
      .split(/[\n,;]+/)
      .map(e => e.trim())
      .filter(e => e.length > 0 && /\S+@\S+\.\S+/.test(e))
    if (!businessId) return
    if (emails.length === 0) {
      showToast('Enter at least one valid email (one per line, or comma-separated).', 'error')
      return
    }
    const requestBusinessId = businessId
    setSendingBulk(true)
    setBulkResults([])
    const results: { email: string; ok: boolean; url?: string }[] = []
    for (const email of emails) {
      const result = await createInvite(email, bulkRole, requestBusinessId)
      if (activeBusinessRef.current !== requestBusinessId) return
      if (result && result.seatAvailable && result.joinUrl) {
        results.push({ email, ok: true, url: `${window.location.origin}${result.joinUrl}` })
      } else {
        results.push({ email, ok: false })
      }
    }
    setBulkResults(results)
    const succeeded = results.filter(r => r.ok).length
    const failed = results.length - succeeded
    if (succeeded > 0) {
      showToast(`${succeeded} invite(s) created${failed > 0 ? `, ${failed} failed (seat limit or duplicate)` : ''}.`, succeeded === results.length ? 'success' : 'error')
    } else {
      showToast('No invites created — seat limit reached or all emails already have pending invites.', 'error')
    }
    await loadPendingInvites(requestBusinessId)
    if (activeBusinessRef.current === requestBusinessId) setSendingBulk(false)
  }

  const copyInviteUrl = async (token: string) => {
    const url = `${window.location.origin}/join/${token}`
    await navigator.clipboard?.writeText(url).catch(() => {})
    showToast('Invite link copied to clipboard.', 'success')
  }

  const startEditRoles = (member: TeamMember) => {
    setEditingRoles(member.id)
    setSelectedRoles(member.functional_roles || [])
  }

  const cancelEditRoles = () => {
    setEditingRoles(null)
    setSelectedRoles([])
  }

  const toggleRole = (roleId: string) => {
    setSelectedRoles(prev => 
      prev.includes(roleId) 
        ? prev.filter(r => r !== roleId)
        : [...prev, roleId]
    )
  }

  const saveRoles = async (memberId: string) => {
    if (!businessId) return
    const requestBusinessId = businessId
    const targetMember = members.find(member => member.id === memberId && member.business_id === requestBusinessId)
    if (!targetMember || selectedRoles.some(roleId => !functionalRoles.some(role => role.id === roleId))) {
      showToast('The selected person or role no longer belongs to this workspace. Refresh and try again.', 'error')
      return
    }
    setSaving(true)
    try {
      // Supabase returns { error } rather than throwing, so an unchecked
      // delete/insert reported success after wiping the member's roles. Read
      // the existing set first so a failed insert can be restored.
      const { data: existing, error: readError } = await supabase
        .from('staff_functional_roles')
        .select('functional_role_id')
        .eq('staff_id', memberId)
      if (readError) throw readError
      if (activeBusinessRef.current !== requestBusinessId) return
      const previousRoleIds = (existing ?? []).map((row: { functional_role_id: string }) => row.functional_role_id)

      const { error: deleteError } = await supabase
        .from('staff_functional_roles')
        .delete()
        .eq('staff_id', memberId)
      if (deleteError) throw deleteError
      // Once the delete succeeds, finish the replacement/rollback even if the
      // user switches workspaces; abandoning this sequence would strip roles.

      // Insert new mappings
      if (selectedRoles.length > 0) {
        const inserts = selectedRoles.map(roleId => ({
          staff_id: memberId,
          functional_role_id: roleId,
        }))
        const { error: insertError } = await supabase
          .from('staff_functional_roles')
          .insert(inserts)
        if (insertError) {
          // The delete already succeeded, so the member currently has NO roles.
          // Put the previous set back rather than leaving them stripped.
          if (previousRoleIds.length > 0) {
            const { error: restoreError } = await supabase.from('staff_functional_roles').insert(
              previousRoleIds.map(roleId => ({ staff_id: memberId, functional_role_id: roleId })),
            )
            if (restoreError) {
              // Both writes failed: the member has lost their roles. Say so
              // rather than reporting a generic failure.
              throw new Error(
                `Roles were cleared and could not be restored (${restoreError.message}). Reassign them manually.`,
              )
            }
          }
          throw insertError
        }
      }

      if (activeBusinessRef.current !== requestBusinessId) return
      // Update local state
      setMembers(prev => prev.map(m => 
        m.id === memberId ? { ...m, functional_roles: selectedRoles } : m
      ))
      setEditingRoles(null)
      showToast('Roles updated', 'success')
    } catch (err) {
      console.error('Failed to save roles:', err)
      // A restore failure is a different, more serious outcome than a rejected
      // save: the member's roles are gone and need reassigning by hand.
      const detail = err instanceof Error ? err.message : ''
      showToast(
        detail.includes('could not be restored')
          ? detail
          : 'Roles were not changed. The previous roles were kept — please try again.',
        'error',
      )
    } finally {
      if (activeBusinessRef.current === requestBusinessId) setSaving(false)
    }
  }

  


  const activeMembers = members.filter(m => m.is_active !== false && m.id !== showOffboard?.id)

  const reactivateMember = async (member: TeamMember) => {
    if (!businessId || member.business_id !== businessId || !members.some(item => item.id === member.id && item.business_id === businessId)) return
    const requestBusinessId = businessId
    setReactivating(member.id)
    try {
      const { error } = await supabase.rpc('reactivate_staff', { p_staff_id: member.id })
      if (error) throw error
      if (activeBusinessRef.current !== requestBusinessId) return
      showToast(`${member.name} is active again. Previous responsibilities remain with the successor until reassigned.`, 'success')
      await loadData(requestBusinessId)
    } catch (err) {
      console.error('Failed to reactivate staff:', err)
      showToast((err as any)?.message || 'Could not reactivate this staff member.', 'error')
    } finally {
      if (activeBusinessRef.current === requestBusinessId) setReactivating(null)
    }
  }

  const openOffboarding = (member: TeamMember) => {
    if (!businessId || member.business_id !== businessId || !members.some(item => item.id === member.id && item.business_id === businessId)) return
    setShowOffboard(member)
    setOffboardSuccessor('')
    setOffboardReason('')
  }

  const closeOffboarding = () => {
    if (offboarding) return
    setShowOffboard(null)
    setOffboardSuccessor('')
    setOffboardReason('')
  }

  const confirmOffboarding = async () => {
    if (!businessId || !showOffboard || showOffboard.business_id !== businessId || !members.some(member => member.id === showOffboard.id && member.business_id === businessId) || !offboardSuccessor || !members.some(member => member.id === offboardSuccessor && member.business_id === businessId)) {
      showToast('Choose the person who will take over this staff member’s active responsibilities.', 'error')
      return
    }
    const requestBusinessId = businessId
    setOffboarding(true)
    try {
      const { data, error } = await supabase.rpc('offboard_staff', {
        p_staff_id: showOffboard.id,
        p_successor_staff_id: offboardSuccessor,
        p_reason: offboardReason || null,
        p_effective_at: new Date().toISOString(),
      })
      if (error) throw error
      if (activeBusinessRef.current !== requestBusinessId) return
      const successor = members.find(m => m.id === offboardSuccessor && m.business_id === requestBusinessId)
      showToast(`${showOffboard.name} has been offboarded. Historical records were preserved and active responsibilities transferred to ${successor?.name || 'the successor'}.`, 'success')
      console.info('Staff offboarding completed', data)
      closeOffboarding()
      await loadData(requestBusinessId)
    } catch (err) {
      console.error('Failed to offboard staff:', err)
      showToast((err as any)?.message || 'Could not complete staff offboarding.', 'error')
    } finally {
      if (activeBusinessRef.current === requestBusinessId) setOffboarding(false)
    }
  }

  const getRoleLabels = (roleIds: string[] | undefined) => {
    if (!roleIds || roleIds.length === 0) return []
    return roleIds
      .map(id => functionalRoles.find(r => r.id === id)?.name)
      .filter(Boolean) as string[]
  }

  return (
    <div className="max-w-6xl mx-auto">
      <AvenizePageHeader title="People" description="Team members, roles and access">
        <div className="flex flex-wrap items-center gap-2">
          {teamLimitLoading && <span role="status" className="text-xs text-[var(--av-text-secondary)]">Checking seat availability…</span>}
          {teamLimitError && <span role="alert" className="max-w-xs text-xs text-[var(--av-danger)]">{teamLimitError}</span>}
          {!teamLimitLoading && !teamLimitError && (
            <span className="text-xs px-2 py-1 rounded" style={{
              color: canAddTeamMember ? 'var(--av-text-muted, #5F6368)' : 'var(--av-warning, #B45309)',
              background: canAddTeamMember ? 'var(--av-surface-2, #F1F3F4)' : 'rgba(180,83,9,0.08)',
            }}>
              {teamCount}{teamLimit >= 1000000 ? '' : `/${teamLimit}`} seats
            </span>
          )}
          <button
            disabled={teamLimitLoading || Boolean(teamLimitError)}
            title={teamLimitError ?? (teamLimitLoading ? 'Checking team seat availability…' : undefined)}
            onClick={() => teamLimitError ? showToast(teamLimitError, 'error') : canAddTeamMember ? setShowInvite(true) : showToast('Team limit reached. Upgrade your plan to add more members.', 'error')}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm font-medium disabled:opacity-50 disabled:cursor-not-allowed"
          >
            <Plus size={16} /> Invite Team
          </button>
          <button
            disabled={teamLimitLoading || Boolean(teamLimitError) || !canAddTeamMember}
            title={teamLimitError ?? (!canAddTeamMember ? 'Team limit reached or seat availability is unverified.' : undefined)}
            onClick={() => setShowBulk(true)}
            className="flex items-center gap-2 px-4 py-2 rounded-lg border text-sm font-medium disabled:opacity-50 disabled:cursor-not-allowed"
            style={{ borderColor: 'var(--av-border, #E8EAED)', color: 'var(--av-text, #202124)' }}
          >
            <Upload size={16} /> Bulk Invite
          </button>
        </div>
      </AvenizePageHeader>

           {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
          <div className="flex items-center gap-2 text-[var(--av-text)] text-sm mb-1">
            <Users size={16} />
            <span>Total Team</span>
          </div>
          <p className="text-2xl font-bold">{members.length}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
          <div className="flex items-center gap-2 text-[var(--av-text)] text-sm mb-1">
            <UserCog size={16} />
            <span>Functional Roles</span>
          </div>
          <p className="text-2xl font-bold">{functionalRoles.length}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)] col-span-2">
          <div className="flex items-center gap-2 text-[var(--av-text)] text-sm mb-1">
            <Search size={16} />
            <span>Search</span>
          </div>
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search by name, email, or role..."
            className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm mt-1"
          />
        </div>
      </div>

      {/* Member-kind filter: narrows the roster by account identity. UX only — access stays role+RLS. */}
      <div className="flex items-center gap-2 flex-wrap">
        {(['all', 'owner', 'staff', 'consultant', 'vendor', 'expert', 'partner'] as const).map((k) => (
          <button
            key={k}
            onClick={() => setKindFilter(k)}
            className={`px-3 py-1.5 rounded-full text-xs font-medium ${
              kindFilter === k
                ? 'bg-[var(--av-primary)] text-white'
                : 'bg-[var(--av-surface-elevated)] text-[var(--av-text-secondary)] border border-[var(--av-border)]'
            }`}
          >
            {k === 'all' ? 'All members' : memberKindLabel(k)}
          </button>
        ))}
      </div>

      {/* Team List */}
      <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
        {filteredMembers.length > 0 ? (
        <table className="w-full">
          <thead className="bg-[var(--av-surface-2)]">
            <tr>
              <th className="text-left px-4 py-3 text-sm font-medium text-[var(--av-text-secondary)]">Name</th>
              <th className="text-left px-4 py-3 text-sm font-medium text-[var(--av-text-secondary)] hidden md:table-cell">Email</th>
              <th className="text-left px-4 py-3 text-sm font-medium text-[var(--av-text-secondary)] hidden lg:table-cell">Permission</th>
              <th className="text-left px-4 py-3 text-sm font-medium text-[var(--av-text-secondary)]">Functional Roles</th>
              <th className="text-left px-4 py-3 text-sm font-medium text-[var(--av-text-secondary)] hidden lg:table-cell">Joined</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-black/[0.06]">
            {filteredMembers.map((member) => (
              <tr key={member.id} className="hover:bg-[var(--av-surface-2)]">
                <td className="px-4 py-3">
                  <div className="flex items-center gap-3">
                    {member.is_active === false && (
                      <span className="w-2 h-2 rounded-full bg-black/30" title="Former staff" />
                    )}
                    <Avatar name={member.name} src={member.avatar_url} size={40} className="shrink-0" />
                    <div>
                      <span className="font-medium">{member.name}</span>
                      {member.is_active === false && <div className="text-xs text-[var(--av-text-muted)]">Former staff</div>}
                    </div>
                  </div>
                </td>
                <td className="px-4 py-3 hidden md:table-cell">
                  <span className="text-sm text-[var(--av-text-secondary)]">{member.email}</span>
                </td>
                <td className="px-4 py-3 hidden lg:table-cell">
                  <div className="flex items-center gap-1.5 flex-wrap">
                    <span className="text-xs px-2 py-1 rounded-full bg-black/[0.05] capitalize">{member.role || 'staff'}</span>
                    {isAdmin ? (
                      <select
                        value={member.member_kind || 'staff'}
                        onChange={async (e) => {
                          const targetBusinessId = businessId
                          if (!targetBusinessId || member.business_id !== targetBusinessId) return
                          const nextKind = e.target.value
                          const ok = await setMemberKind(member.id, nextKind)
                          if (activeBusinessRef.current !== targetBusinessId) return
                          if (ok) {
                            setMembers((prev) => prev.map((m) => (m.id === member.id ? { ...m, member_kind: nextKind } : m)))
                            showToast(`${member.name} reclassified as ${memberKindLabel(nextKind)}.`, 'success')
                          } else {
                            showToast('Could not change member kind.', 'error')
                          }
                        }}
                        className={`text-xs px-2 py-1 rounded-full capitalize border-0 cursor-pointer ${MEMBER_KIND_CONFIG[(member.member_kind || 'staff') as MemberKind]?.classes || ''}`}
                        title="Member kind (account identity)"
                      >
                        <option value="owner">Owner</option>
                        <option value="staff">Staff</option>
                        <option value="consultant">Consultant</option>
                        <option value="vendor">Vendor</option>
                        <option value="expert">Expert</option>
                        <option value="partner">Partner</option>
                      </select>
                    ) : (
                      <span className={`text-xs px-2 py-1 rounded-full capitalize ${MEMBER_KIND_CONFIG[(member.member_kind || 'staff') as MemberKind]?.classes || 'bg-black/[0.05]'}`}>
                        {memberKindLabel(member.member_kind || 'staff')}
                      </span>
                    )}
                  </div>
                </td>
                <td className="px-4 py-3">
                  {editingRoles === member.id ? (
                    <div className="flex items-center gap-2">
                      <select
                        className="text-sm border border-[var(--av-border)] rounded px-2 py-1"
                        value=""
                        onChange={() => {}}
                      >
                        <option value="">Select roles...</option>
                      </select>
                    </div>
                  ) : (
                    <div className="flex items-center gap-2 flex-wrap">
                      {getRoleLabels(member.functional_roles).length > 0 ? (
                        getRoleLabels(member.functional_roles).map((label, i) => (
                          <span key={i} className="text-xs px-2 py-1 rounded-full bg-[var(--av-primary-subtle)] text-[var(--av-text)]">
                            {label}
                          </span>
                        ))
                      ) : (
                        <span className="text-sm text-[var(--av-text)]">-</span>
                      )}
                      {isAdmin && member.role !== 'owner' && (
                        <button
                          onClick={() => startEditRoles(member)}
                          className="p-1 hover:bg-black/[0.05] rounded"
                          title="Edit roles"
                        >
                          <UserCog size={14} className="text-[var(--av-text)]" />
                        </button>
                      )}
                    </div>
                  )}
                </td>
                <td className="px-4 py-3 hidden lg:table-cell">
                  <div className="flex items-center gap-2">
                    <span className="text-sm text-[var(--av-text)]">{formatDate(new Date(member.joined_at || member.created_at || ''))}</span>
                    {isAdmin && member.is_active === false && (
                      <button
                        onClick={() => reactivateMember(member)}
                        disabled={reactivating === member.id}
                        className="text-xs px-2 py-1 rounded-lg border border-emerald-200 text-emerald-700 hover:bg-emerald-50 disabled:opacity-50"
                        title="Reactivate staff member"
                      >
                        {reactivating === member.id ? 'Reactivating…' : 'Reactivate'}
                      </button>
                    )}
                    {isAdmin && member.is_active !== false && member.role !== 'owner' && (
                      <button
                        onClick={() => openOffboarding(member)}
                        className="p-1.5 rounded-lg hover:bg-red-50 text-red-600"
                        title="Offboard staff member"
                        aria-label={`Offboard ${member.name}`}
                      >
                        <UserMinus size={15} />
                      </button>
                    )}
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        ) : members.length === 0 ? (
          <EmptyState
            icon={Users}
            title="Your team starts here"
            description="Invite the people who move work forward. Once they join, you can assign roles, share responsibilities and see your team take shape."
            action={{ label: 'Invite your team', onClick: () => canAddTeamMember ? setShowInvite(true) : showToast('Team limit reached. Upgrade your plan to add more members.', 'error') }}
            gamified
            milestone="Build your first team"
            hint="Start with the people responsible for your most important work."
            tip="You can invite staff, consultants, vendors, experts and partners."
          />
        ) : (
          <AvenizeState
            kind="no-results"
            title="No team members match these filters"
            description="Try another name, email or member type, or clear the filters to see the full team."
            action={{ label: 'Clear filters', onClick: () => { setSearch(''); setKindFilter('all') } }}
          />
        )}
      </div>


      {/* Staff Offboarding Modal */}
      {showOffboard && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-[60]">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-6 w-full max-w-lg mx-4 shadow-xl">
            <div className="flex items-start justify-between mb-4">
              <div>
                <div className="flex items-center gap-2">
                  <UserMinus size={20} className="text-red-600" />
                  <h2 className="text-lg font-bold">Offboard {showOffboard.name}</h2>
                </div>
                <p className="text-sm text-[var(--av-text-secondary)] mt-1">
                  Their access will be removed, but their organization’s history stays intact.
                </p>
              </div>
              <button onClick={closeOffboarding} disabled={offboarding} className="p-1 hover:bg-black/[0.05] rounded">
                <X size={20} />
              </button>
            </div>

            <div className="rounded-xl border border-[var(--av-border)] p-4 mb-4 bg-[var(--av-surface-2)]">
              <p className="text-sm font-semibold mb-2">What Avenize will do</p>
              <ul className="space-y-2 text-sm text-[var(--av-text-secondary)]">
                <li>• Disable {showOffboard.name}’s organization access.</li>
                <li>• Keep their historical CRM, finance, HR, attendance, documents, meetings and audit history.</li>
                <li>• Keep historical authorship as “{showOffboard.name} · Former Staff”.</li>
                <li>• Transfer active operational responsibilities to the successor below.</li>
                <li>• Record an auditable offboarding case and transfer log.</li>
              </ul>
            </div>

            {activeMembers.length === 0 ? (
              <div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">
                There is no eligible active successor in this organization. Add or reactivate another team member before offboarding {showOffboard.name}.
              </div>
            ) : (
              <>
                <label className="block text-sm font-medium mb-1">Who takes over active responsibilities?</label>
                <select
                  value={offboardSuccessor}
                  onChange={(e) => setOffboardSuccessor(e.target.value)}
                  className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-4"
                  disabled={offboarding}
                >
                  <option value="">Choose a successor...</option>
                  {activeMembers.map(m => (
                    <option key={m.id} value={m.id}>{m.name} — {m.role}</option>
                  ))}
                </select>

                <label className="block text-sm font-medium mb-1">Reason (optional)</label>
                <textarea
                  value={offboardReason}
                  onChange={(e) => setOffboardReason(e.target.value)}
                  placeholder="Resigned, contract ended, terminated, transferred..."
                  rows={3}
                  className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-5"
                  disabled={offboarding}
                />

                <div className="rounded-xl border border-red-200 bg-red-50 p-4 mb-5">
                  <p className="text-sm font-semibold text-red-900">This is an access change</p>
                  <p className="text-xs text-red-800 mt-1">
                    Avenize will not delete the employee’s business records. It will deactivate the staff identity and transfer active ownership where supported.
                  </p>
                </div>
              </>
            )}

            <div className="flex gap-3">
              <button onClick={closeOffboarding} disabled={offboarding} className="flex-1 px-4 py-2.5 rounded-lg border border-[var(--av-border)] text-sm">
                Cancel
              </button>
              <button
                onClick={confirmOffboarding}
                disabled={offboarding || !offboardSuccessor || activeMembers.length === 0}
                className="flex-1 px-4 py-2.5 rounded-lg bg-red-600 text-white text-sm font-medium disabled:opacity-50"
              >
                {offboarding ? 'Securing records...' : 'Complete Offboarding'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Edit Roles Modal */}
      {editingRoles && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-6 w-full max-w-md mx-4">
            <div className="flex items-center justify-between mb-4">
              <h2 className="text-lg font-bold">Edit Functional Roles</h2>
              <button onClick={cancelEditRoles} className="p-1 hover:bg-black/[0.05] rounded">
                <X size={20} />
              </button>
            </div>
            <p className="text-sm text-[var(--av-text-secondary)] mb-4">
              Select the functional roles for this team member. They'll see tools from all selected roles.
            </p>
            <div className="space-y-2 mb-6">
              {functionalRoles.length === 0 ? (
                <p className="text-sm text-[var(--av-text)]">No roles configured yet.</p>
              ) : (
                functionalRoles.map((role) => (
                  <label
                    key={role.id}
                    className="flex items-center gap-3 p-3 rounded-lg border border-[var(--av-border)] hover:bg-[var(--av-surface-2)] cursor-pointer"
                  >
                    <input
                      type="checkbox"
                      checked={selectedRoles.includes(role.id)}
                      onChange={() => toggleRole(role.id)}
                      className="w-4 h-4 rounded"
                    />
                    <div>
                      <p className="font-medium text-sm">{role.name}</p>
                      {role.description && (
                        <p className="text-xs text-[var(--av-text)]">{role.description}</p>
                      )}
                    </div>
                  </label>
                ))
              )}
            </div>
            <div className="flex gap-3">
              <button
                onClick={cancelEditRoles}
                className="flex-1 px-4 py-2 rounded-lg border border-[var(--av-border)] text-sm"
              >
                Cancel
              </button>
              <button
                onClick={() => saveRoles(editingRoles)}
                disabled={saving}
                className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50"
              >
                {saving ? 'Saving...' : 'Save'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Invite Modal */}
      {showInvite && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-6 w-full max-w-md mx-4">
            <h2 className="text-lg font-bold mb-4">Invite Team Member</h2>
            <input
              type="email"
              value={inviteEmail}
              onChange={(e) => setInviteEmail(e.target.value)}
              placeholder="Enter email address..."
              className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-3"
            />
            <select
              value={inviteRole}
              onChange={(e) => setInviteRole(e.target.value)}
              className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-3"
            >
              <option value="staff">Staff</option>
              <option value="team_lead">Team Lead</option>
              <option value="manager">Manager</option>
              <option value="admin">Admin</option>
            </select>
            <label className="block text-xs mb-1" style={{ color: 'var(--av-text-muted, #5F6368)' }}>
              Member kind — who this person is to your business
            </label>
            <select
              value={inviteKind}
              onChange={(e) => setInviteKind(e.target.value as MemberKind)}
              className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-4"
            >
              {INVITABLE_KINDS.map((k) => (
                <option key={k} value={k}>{memberKindLabel(k)}</option>
              ))}
            </select>
            {lastInviteUrl && (
              <div className="mb-4 p-3 rounded-lg" style={{ background: 'var(--av-surface-2, #F1F3F4)' }}>
                <p className="text-xs mb-1" style={{ color: 'var(--av-text-muted, #5F6368)' }}>
                  Invite link (share via WhatsApp, email, or SMS):
                </p>
                <div className="flex items-center gap-2">
                  <code className="text-xs flex-1 truncate">{lastInviteUrl}</code>
                  <button onClick={() => navigator.clipboard?.writeText(lastInviteUrl).catch(() => {})} className="text-[var(--av-primary)]">
                    <Copy size={14} />
                  </button>
                </div>
              </div>
            )}
            <div className="flex gap-3">
              <button
                onClick={() => { setShowInvite(false); setLastInviteUrl(null) }}
                className="flex-1 px-4 py-2 rounded-lg border border-[var(--av-border)] text-sm"
              >
                Close
              </button>
              <button
                onClick={sendInvite}
                disabled={sendingInvite || !inviteEmail}
                className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50"
              >
                {sendingInvite ? 'Creating...' : 'Create Invite'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Bulk Invite Modal */}
      {showBulk && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-6 w-full max-w-lg mx-4 max-h-[85vh] overflow-y-auto">
            <h2 className="text-lg font-bold mb-1">Bulk Invite Team</h2>
            <p className="text-xs mb-4" style={{ color: 'var(--av-text-muted, #5F6368)' }}>
              Paste one email per line (or comma-separated). Each invite creates a join link you can share. Seats are enforced per invite.
            </p>
            <select
              value={bulkRole}
              onChange={(e) => setBulkRole(e.target.value)}
              className="w-full rounded-lg border border-[var(--av-border)] px-4 py-2.5 text-sm mb-3"
            >
              <option value="staff">All Staff</option>
              <option value="team_lead">All Team Lead</option>
              <option value="manager">All Manager</option>
              <option value="admin">All Admin</option>
            </select>
            <textarea
              value={bulkEmails}
              onChange={(e) => setBulkEmails(e.target.value)}
              placeholder={'ada@company.com\ntunde@company.com\nfatima@company.com'}
              rows={6}
              className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm mb-3 font-mono"
            />
            {bulkResults.length > 0 && (
              <div className="mb-3 max-h-40 overflow-y-auto space-y-1">
                {bulkResults.map((r, i) => (
                  <div key={i} className="flex items-center gap-2 text-xs p-2 rounded" style={{ background: 'var(--av-surface-2, #F1F3F4)' }}>
                    {r.ok ? <Check size={12} style={{ color: 'var(--av-success, #34A853)' }} /> : <X size={12} style={{ color: 'var(--av-danger, #EA4335)' }} />}
                    <span className="flex-1 truncate">{r.email}</span>
                    {r.ok && r.url && (
                      <button onClick={() => navigator.clipboard?.writeText(r.url!).catch(() => {})} className="text-[var(--av-primary)]">
                        <Copy size={12} />
                      </button>
                    )}
                  </div>
                ))}
              </div>
            )}
            <div className="flex gap-3">
              <button onClick={() => { setShowBulk(false); setBulkEmails(''); setBulkResults([]) }} className="flex-1 px-4 py-2 rounded-lg border border-[var(--av-border)] text-sm">
                Close
              </button>
              <button
                onClick={sendBulkInvites}
                disabled={sendingBulk || !bulkEmails.trim()}
                className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50"
              >
                {sendingBulk ? 'Creating invites...' : `Create Invites`}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Pending Invites */}
      {pendingInvites.length > 0 && (
        <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 mb-3">
            <Clock size={16} style={{ color: 'var(--av-text-muted, #5F6368)' }} />
            <h3 className="text-sm font-semibold">Pending Invites ({pendingInvites.length})</h3>
          </div>
          <div className="space-y-2">
            {pendingInvites.map(inv => (
              <div key={inv.id} className="flex items-center gap-3 py-2 border-b border-[var(--av-border)] last:border-0">
                <Mail size={14} style={{ color: 'var(--av-text-muted, #5F6368)' }} />
                <div className="flex-1 min-w-0">
                  <p className="text-sm truncate">{inv.email}</p>
                  <p className="text-xs" style={{ color: 'var(--av-text-muted, #5F6368)' }}>
                    {inv.role} {inv.expires_at && `• expires ${formatDate(new Date(inv.expires_at))}`}
                  </p>
                </div>
                <button onClick={() => copyInviteUrl(inv.token)} className="text-[var(--av-primary)] p-1" title="Copy join link">
                  <Copy size={14} />
                </button>
                {isAdmin && (
                  <button onClick={() => handleRevokeInvite(inv.id)} className="p-1" style={{ color: 'var(--av-danger, #EA4335)' }} title="Revoke invite">
                    <Trash2 size={14} />
                  </button>
                )}
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Contextual Feature Suggestions */}
      <FeatureSuggestions suggestions={[
        { label: 'Chat', path: '/app/chat', description: 'Message team members' },
        { label: 'Time', path: '/app/time', description: 'Track attendance' },
        { label: 'Tasks', path: '/app/tasks', description: 'Assign tasks' },
      ]} />
    </div>
  )
}

