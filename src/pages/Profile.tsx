import { useEffect, useRef, useState, type FormEvent } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useWorkspaceSelection } from '../lib/useWorkspaceSelection'
import { TOOLS } from '../lib/useToolAccess'
import { roleLabel } from '../lib/roleHomeConfig'
import { deriveFunction, functionLabel, deriveSeniority, seniorityLabel } from '../lib/functionHome'
import { useAvenizeDialog } from '../components/AvenizeDialog'
import { AlertTriangle, Briefcase, Camera, Check, Loader2, Shield, Trash2, X } from 'lucide-react'
import { checkPasswordCompromised, passwordSecurityMessage } from '../lib/passwordSecurity'
import { resolvePasswordIdentityState, type PasswordIdentityState } from '../lib/passwordIdentity'

export default function Profile() {
  const navigate = useNavigate()
  const { staff, refreshStaff } = useAuth()
  const { selectedTools, toggleTool, selectionCompleted } = useWorkspaceSelection()
  const { confirm: dialogConfirm } = useAvenizeDialog()
  const fileInputRef = useRef<HTMLInputElement>(null)
  const [searchParams, setSearchParams] = useSearchParams()
  const requestedTab = searchParams.get('tab')
  const [activeTab, setActiveTab] = useState<'profile' | 'tools' | 'security'>(
    requestedTab === 'tools' || requestedTab === 'security' ? requestedTab : 'profile',
  )

  // Keep the tab in the URL so a deep link (e.g. "Change Password" from
  // Security) lands on the right tab and the browser back button works.
  useEffect(() => {
    const next = searchParams.get('tab')
    if (next === 'tools' || next === 'security') setActiveTab(next)
    else if (!next) setActiveTab('profile')
  }, [searchParams])

  function selectTab(tab: 'profile' | 'tools' | 'security') {
    setActiveTab(tab)
    setSearchParams(tab === 'profile' ? {} : { tab }, { replace: true })
  }

  const [fullName, setFullName] = useState('')
  const [email, setEmail] = useState('')
  const [phone, setPhone] = useState('')
  const [jobTitle, setJobTitle] = useState('')
  const [department, setDepartment] = useState('')
  const [avatarUrl, setAvatarUrl] = useState<string | null>(null)
  const [dateOfBirth, setDateOfBirth] = useState('')
  const [pronouns, setPronouns] = useState('')
  const [bio, setBio] = useState('')
  const [hobbies, setHobbies] = useState('')
  const [location, setLocation] = useState('')
  const [emergencyContact, setEmergencyContact] = useState('')
  const [uploadingAvatar, setUploadingAvatar] = useState(false)
  const [profileLoading, setProfileLoading] = useState(false)

  const [currentPassword, setCurrentPassword] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [securityLoading, setSecurityLoading] = useState(false)
  const [passwordIdentityState, setPasswordIdentityState] = useState<PasswordIdentityState>('unknown')

  const [message, setMessage] = useState('')
  const [error, setError] = useState('')
  const [showDeleteConfirm, setShowDeleteConfirm] = useState(false)
  const [deleteConfirmText, setDeleteConfirmText] = useState('')
  const [deletingAccount, setDeletingAccount] = useState(false)
  const [deleteStatus, setDeleteStatus] = useState<string | null>(null)

  useEffect(() => {
    if (!staff) return
    setFullName(staff.full_name || staff.name || '')
    setEmail(staff.user?.email || '')
    setPhone(staff.phone || '')
    setJobTitle(staff.job_title || '')
    setDepartment(staff.department || '')
    setAvatarUrl(staff.avatar_url || null)
    setPronouns(staff.pronouns || '')
    setBio(staff.bio || '')
    setHobbies(staff.hobbies || '')
    setLocation(staff.location || '')
  }, [staff])

  // Personal HR fields are not part of the readable staff row; they come from a
  // self-scoped RPC so the form can round-trip them without wiping stored values.
  useEffect(() => {
    if (!staff?.id) return
    let active = true
    void supabase.rpc('staff_hr_sensitive', { p_staff_id: staff.id }).then(({ data }) => {
      if (!active) return
      const row = Array.isArray(data) ? data[0] : data
      setDateOfBirth(row?.date_of_birth || '')
      setEmergencyContact(row?.emergency_contact || '')
    })
    return () => { active = false }
  }, [staff?.id])

  useEffect(() => {
    let active = true
    void supabase.auth.getUserIdentities().then(({ data, error: identityError }) => {
      if (!active) return
      setPasswordIdentityState(resolvePasswordIdentityState(data?.identities, identityError))
    })
    return () => { active = false }
  }, [])

  useEffect(() => {
    if (!staff?.user_id) return
    void supabase
      .from('account_deletion_requests')
      .select('status')
      .eq('user_id', staff.user_id)
      .order('requested_at', { ascending: false })
      .limit(1)
      .maybeSingle()
      .then(({ data }) => setDeleteStatus((data?.status as string | undefined) || null))
  }, [staff?.user_id])

  const handleAvatarUpload = async (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0]
    if (!file || !staff?.user_id) return
    if (file.size > 2 * 1024 * 1024) {
      setError('Avatar must be 2MB or smaller.')
      return
    }

    setUploadingAvatar(true)
    setError('')
    const extension = file.name.split('.').pop()?.toLowerCase() || 'jpg'
    const fileName = `${staff.user_id}-${Date.now()}.${extension}`

    const { error: uploadError } = await supabase.storage.from('avatars').upload(fileName, file, {
      cacheControl: '3600',
      upsert: true,
    })

    if (uploadError) {
      setError('Failed to upload avatar.')
      setUploadingAvatar(false)
      return
    }

    const { data: publicData } = supabase.storage.from('avatars').getPublicUrl(fileName)
    const { error: updateError } = await supabase.from('staff').update({ avatar_url: publicData.publicUrl }).eq('id', staff.id)
    if (updateError) {
      setError('Failed to save avatar.')
    } else {
      setAvatarUrl(publicData.publicUrl)
      await refreshStaff()
      setMessage('Profile photo updated.')
    }
    setUploadingAvatar(false)
  }

  const handleProfileSubmit = async (event: FormEvent) => {
    event.preventDefault()
    if (!staff?.id) return
    setProfileLoading(true)
    setError('')
    setMessage('')

    const { error: updateError } = await supabase.from('staff').update({
      full_name: fullName,
      phone,
      job_title: jobTitle || null,
      department: department || null,
      date_of_birth: dateOfBirth || null,
      pronouns: pronouns || null,
      bio: bio || null,
      hobbies: hobbies || null,
      location: location || null,
      emergency_contact: emergencyContact || null,
    }).eq('id', staff.id)

    if (updateError) setError(updateError.message)
    else {
      const { error: authError } = await supabase.auth.updateUser({ data: { full_name: fullName } })
      if (authError) console.error('Auth update error:', authError)
      await refreshStaff()
      setMessage('Profile updated successfully.')
    }
    setProfileLoading(false)
  }

  const handlePasswordChange = async (event: FormEvent) => {
    event.preventDefault()
    setError('')
    setMessage('')
    if (newPassword.length < 8) {
      setError('Password must be at least 8 characters.')
      return
    }
    if (newPassword !== confirmPassword) {
      setError('Passwords do not match.')
      return
    }
    if (passwordIdentityState === 'unknown') {
      setError('We could not verify your sign-in method. Refresh the page and try again.')
      return
    }
    if (passwordIdentityState === 'password' && !currentPassword.trim()) {
      setError('Enter your current password to continue.')
      return
    }

    setSecurityLoading(true)
    const passwordCheck = await checkPasswordCompromised(newPassword)
    const passwordSecurityError = passwordSecurityMessage(passwordCheck)
    if (passwordSecurityError) {
      setError(passwordSecurityError)
      setSecurityLoading(false)
      return
    }

    const { error: updateError } = passwordIdentityState === 'password'
      ? await supabase.auth.updateUser({
          password: newPassword,
          current_password: currentPassword,
        })
      : await supabase.auth.updateUser({ password: newPassword })
    if (updateError) setError(updateError.message)
    else {
      setMessage('Password updated successfully.')
      setCurrentPassword('')
      setNewPassword('')
      setConfirmPassword('')
    }
    setSecurityLoading(false)
  }

  const handleDeleteAccount = async () => {
    if (deleteConfirmText !== 'DELETE' || deletingAccount) return
    const confirmed = await dialogConfirm('Request deletion of this Avenize account? Personal account data will be processed for deletion subject to lawful retention, legal holds and organization-owned records.', {
      tone: 'danger',
      title: 'Delete this account?',
      confirmLabel: 'Request deletion',
      cancelLabel: 'Keep my account',
    })
    if (!confirmed) return

    setDeletingAccount(true)
    setError('')
    setMessage('')
    const { data, error: deletionError } = await supabase.rpc('request_account_deletion', {
      p_reason: 'User initiated in-app account deletion request',
    })

    if (deletionError) {
      console.error('Account deletion request error:', deletionError)
      setError('We could not submit the deletion request. Please try again or contact support.')
    } else {
      const status = (data?.status as string | undefined) || 'requested'
      setDeleteStatus(status)
      setShowDeleteConfirm(false)
      setDeleteConfirmText('')
      setMessage(status === 'manual_review'
        ? 'Your deletion request was received and requires manual privacy review. No automatic account deletion has been performed.'
        : 'Deletion request received. Avenize will process your personal account data according to the applicable retention policy and legal holds.')
    }
    setDeletingAccount(false)
  }

  const handleCancelDeletion = async () => {
    if (deletingAccount || !['requested', 'in_review', 'manual_review'].includes(deleteStatus || '')) return
    const confirmed = await dialogConfirm('Withdraw your pending account-deletion request?', {
      tone: 'danger',
      title: 'Cancel deletion request?',
      confirmLabel: 'Withdraw request',
      cancelLabel: 'Keep request',
    })
    if (!confirmed) return

    setDeletingAccount(true)
    setError('')
    const { data, error: cancelError } = await supabase.rpc('cancel_account_deletion')
    if (cancelError || data?.ok !== true) {
      setError('We could not withdraw the deletion request. Please try again or contact support.')
    } else {
      setDeleteStatus('cancelled')
      setMessage('Your account-deletion request has been withdrawn.')
    }
    setDeletingAccount(false)
  }

  const role = staff?.active_role ?? staff?.role ?? 'staff'
  const fn = deriveFunction(staff?.job_title, staff?.department, selectedTools)
  const seniority = deriveSeniority(role)
  const curated = selectionCompleted && selectedTools.length > 0
  const toolIsVisible = (key: string) => !curated || selectedTools.includes(key)

  return (
    <div className="pb-20">
      <div className="flex items-center gap-3 mb-6">
        <button onClick={() => navigate('/app/settings')} className="text-sm text-black/60 hover:text-black" aria-label="Back to settings">← Back</button>
        <div><h1 className="text-xl font-semibold">Account Settings</h1><p className="text-sm text-black/50">Profile, access and privacy controls</p></div>
      </div>

      {(message || error) && <div className={`mb-5 rounded-xl p-3 text-sm ${error ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' : 'bg-[var(--av-success-soft)] text-[var(--av-success)]'}`}>{error || message}</div>}

      <div className="flex flex-wrap gap-1 bg-white rounded-xl p-1 border border-black/[0.06] mb-6 w-fit">
        {([['profile', 'Profile'], ['tools', 'Role & Tools'], ['security', 'Security & Privacy']] as const).map(([key, label]) => (
          <button key={key} type="button" onClick={() => selectTab(key)} className={`px-4 py-2 rounded-lg text-sm font-medium transition ${activeTab === key ? 'bg-[var(--av-primary)] text-white' : 'text-black/60 hover:bg-black/[0.03]'}`}>{label}</button>
        ))}
      </div>

      {activeTab === 'profile' && <>
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6 mb-6">
          <div className="flex flex-col sm:flex-row sm:items-center gap-5">
            <div className="relative shrink-0">
              {avatarUrl ? <img src={avatarUrl} alt={fullName || 'Profile photo'} className="w-24 h-24 rounded-full object-cover" /> : <div className="w-24 h-24 rounded-full avenize-gradient flex items-center justify-center text-white text-3xl font-bold">{fullName?.charAt(0) || '?'}</div>}
              <button type="button" onClick={() => fileInputRef.current?.click()} disabled={uploadingAvatar} className="absolute bottom-0 right-0 w-8 h-8 rounded-full bg-white shadow flex items-center justify-center" aria-label="Change profile photo">{uploadingAvatar ? <Loader2 className="w-4 h-4 animate-spin" /> : <Camera className="w-4 h-4" />}</button>
              <input ref={fileInputRef} type="file" accept="image/jpeg,image/png,image/gif,image/webp" onChange={handleAvatarUpload} className="hidden" />
            </div>
            <div><h2 className="font-semibold text-lg">{fullName || 'Your name'}</h2><p className="text-sm text-black/60">{email}</p><p className="text-xs text-black/40 mt-1">JPG, PNG, GIF or WebP · max 2MB</p></div>
          </div>
        </div>

        <form onSubmit={handleProfileSubmit} className="bg-white rounded-2xl border border-black/[0.06] p-6 space-y-5">
          <div className="grid sm:grid-cols-2 gap-5">
            <label className="block"><span className="block text-sm font-medium mb-1.5">Full name</span><input required value={fullName} onChange={event => setFullName(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Email</span><input type="email" value={email} disabled className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm bg-black/[0.03]" /><span className="block text-xs text-black/40 mt-1">Email cannot be changed here.</span></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Phone</span><input type="tel" value={phone} onChange={event => setPhone(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" placeholder="+234..." /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Job title</span><input value={jobTitle} onChange={event => setJobTitle(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" placeholder="e.g. Sales Manager" /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Department</span><input value={department} onChange={event => setDepartment(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" placeholder="e.g. Sales, Operations, Finance" /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Location</span><input value={location} onChange={event => setLocation(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" placeholder="e.g. Lagos, Nigeria" /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Date of birth</span><input type="date" value={dateOfBirth} onChange={event => setDateOfBirth(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /><span className="block text-xs text-black/40 mt-1">Used for Company Wall birthdays when enabled.</span></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Pronouns</span><input value={pronouns} onChange={event => setPronouns(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" placeholder="e.g. she/her" /></label>
          </div>
          <label className="block"><span className="block text-sm font-medium mb-1.5">About you</span><textarea value={bio} onChange={event => setBio(event.target.value)} rows={4} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm resize-none" placeholder="A short introduction." /></label>
          <div className="grid sm:grid-cols-2 gap-5">
            <label className="block"><span className="block text-sm font-medium mb-1.5">Hobbies & interests</span><input value={hobbies} onChange={event => setHobbies(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /></label>
            <label className="block"><span className="block text-sm font-medium mb-1.5">Emergency contact</span><input value={emergencyContact} onChange={event => setEmergencyContact(event.target.value)} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /><span className="block text-xs text-black/40 mt-1">Visible to authorized HR/admin users.</span></label>
          </div>
          <button disabled={profileLoading} className="w-full rounded-lg bg-[var(--av-primary)] text-white py-3 text-sm font-medium disabled:opacity-50">{profileLoading ? 'Saving…' : 'Save changes'}</button>
        </form>
      </>}

      {activeTab === 'tools' && staff && <div className="space-y-6">
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6"><div className="flex items-start gap-4"><div className="w-11 h-11 rounded-2xl flex items-center justify-center" style={{ background: 'var(--av-primary-soft, var(--av-surface))' }}><Briefcase className="w-5 h-5" style={{ color: 'var(--av-primary)' }} /></div><div><h2 className="font-semibold">Your role</h2><p className="text-sm text-black/60 mt-1">{roleLabel(role)}{seniorityLabel(seniority) ? ` · ${seniorityLabel(seniority)}` : ''} — {functionLabel(fn)} window</p><p className="text-xs text-black/40 mt-2">{staff.job_title || 'No job title set'}{staff.department ? ` · ${staff.department}` : ''}</p></div></div></div>
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6"><div className="flex items-center justify-between gap-4 mb-1"><h2 className="font-semibold">Your tools</h2><span className="text-xs text-black/50">{curated ? `${selectedTools.length} shown` : 'All authorized tools shown'}</span></div><p className="text-sm text-black/50 mb-4">Hide tools you do not use without changing what you are authorized to access.</p><div className="grid sm:grid-cols-2 gap-2">{TOOLS.map(tool => { const used = toolIsVisible(tool.key); return <button key={tool.key} type="button" onClick={() => void toggleTool(tool.key)} className="flex items-center gap-3 p-3 rounded-xl text-left border border-black/[0.06] hover:bg-black/[0.02]"><span className={`w-6 h-6 rounded-full flex items-center justify-center ${used ? 'bg-[var(--av-success)]' : 'bg-black/20'}`}>{used ? <Check size={13} className="text-white" /> : <X size={13} className="text-white" />}</span><span className="min-w-0"><span className="block text-sm font-medium">{tool.label}</span><span className="block text-xs text-black/50 truncate">{tool.description}</span></span></button> })}</div></div>
      </div>}

      {activeTab === 'security' && <div className="space-y-6">
        <form onSubmit={handlePasswordChange} className="bg-white rounded-2xl border border-black/[0.06] p-6 space-y-4"><div className="flex items-center gap-3"><Shield className="w-5 h-5" /><h2 className="font-semibold">{passwordIdentityState === 'oauth' ? 'Set a password' : 'Password'}</h2></div>{passwordIdentityState === 'oauth' ? <p className="text-sm text-black/50">You signed in with Google. You can create an Avenize password here so you can also sign in with your email and password.</p> : passwordIdentityState === 'password' ? <input type="password" autoComplete="current-password" required value={currentPassword} onChange={event => setCurrentPassword(event.target.value)} placeholder="Current password" className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /> : <p className="text-sm text-black/50">We are verifying your sign-in method. Refresh the page before changing your password.</p>}<input type="password" autoComplete="new-password" required value={newPassword} onChange={event => setNewPassword(event.target.value)} placeholder={passwordIdentityState === 'oauth' ? 'Create password' : 'New password'} className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /><input type="password" autoComplete="new-password" required value={confirmPassword} onChange={event => setConfirmPassword(event.target.value)} placeholder="Confirm password" className="w-full rounded-lg border border-black/10 px-4 py-3 text-sm" /><button disabled={securityLoading || passwordIdentityState === 'unknown'} className="w-full rounded-lg bg-[var(--av-primary)] text-white py-3 text-sm font-medium disabled:opacity-50">{securityLoading ? 'Updating…' : passwordIdentityState === 'oauth' ? 'Set password' : 'Update password'}</button></form>
        <div className="bg-white rounded-2xl border border-[var(--av-danger)]/30 p-6"><div className="flex items-start gap-4"><Trash2 className="w-5 h-5 text-[var(--av-danger)] mt-1" /><div className="flex-1"><h2 className="font-semibold text-[var(--av-danger)]">Delete account</h2><p className="text-sm text-black/60 mt-1">Request deletion of your personal Avenize account data. Organization-owned records are handled under retention and legal-hold rules.</p>{deleteStatus ? <div className="mt-4 rounded-lg bg-[var(--av-success-soft)] p-3 text-sm"><strong>Deletion request status: {deleteStatus.replace('_', ' ')}</strong><p className="mt-1 text-black/60">{deleteStatus === 'manual_review' ? 'A privacy operator must review this request. This can be required when business ownership or retention rules need attention.' : deleteStatus === 'completed' ? 'The personal Auth account deletion step is complete. Organization-owned records may remain under applicable retention and legal-hold rules.' : deleteStatus === 'in_review' ? 'Your request is being processed. This status does not mean all personal data has already been erased.' : deleteStatus === 'cancelled' ? 'This deletion request was withdrawn.' : 'Your request is recorded and will be handled under the applicable retention policy.'}</p>{['requested', 'in_review', 'manual_review'].includes(deleteStatus) && <button type="button" onClick={() => void handleCancelDeletion()} disabled={deletingAccount} className="mt-3 px-3 py-2 rounded-lg border border-[var(--av-danger)]/30 text-[var(--av-danger)] text-sm font-medium disabled:opacity-50">{deletingAccount ? 'Withdrawing…' : 'Withdraw deletion request'}</button>}</div> : !showDeleteConfirm ? <button type="button" onClick={() => setShowDeleteConfirm(true)} className="mt-4 px-4 py-2 rounded-lg border border-[var(--av-danger)]/30 text-[var(--av-danger)] text-sm font-medium">Request account deletion</button> : <div className="mt-4 space-y-3"><div className="rounded-lg bg-[var(--av-danger-soft)] p-3 text-xs flex gap-2"><AlertTriangle size={15} className="shrink-0" /><span>Type <strong>DELETE</strong> to confirm. The request is submitted to Avenize's privacy control plane; it does not directly delete organization-owned business records.</span></div><input value={deleteConfirmText} onChange={event => setDeleteConfirmText(event.target.value)} placeholder="Type DELETE" className="w-full rounded-lg border border-[var(--av-danger)]/30 px-4 py-3 text-sm" /><div className="flex gap-2"><button type="button" onClick={() => { setShowDeleteConfirm(false); setDeleteConfirmText('') }} className="flex-1 py-2 rounded-lg border border-black/10 text-sm">Cancel</button><button type="button" onClick={() => void handleDeleteAccount()} disabled={deleteConfirmText !== 'DELETE' || deletingAccount} className="flex-1 py-2 rounded-lg bg-[var(--av-danger)] text-white text-sm disabled:opacity-50">{deletingAccount ? 'Submitting…' : 'Confirm deletion'}</button></div></div>}</div></div></div>
      </div>}
    </div>
  )
}
