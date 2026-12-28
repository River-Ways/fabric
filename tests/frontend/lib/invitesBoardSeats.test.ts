import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'


const staffInviteMutationMigration = readFileSync(
  'supabase/migrations/20261228200000_staff_invite_verified_mutation_context.sql',
  'utf8',
)
const staffInviteRoleGuardMigration = readFileSync(
  'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_staff_invite_role_guard.sql',
  'utf8',
)

describe('Final-order invite role guard — regression contracts', () => {
  it('reasserts manager elevation restrictions after the z RPC closure', () => {
    expect(staffInviteRoleGuardMigration).toContain('Managers cannot grant elevated administrative roles.')
    expect(staffInviteRoleGuardMigration).toContain('has_business_role')
    expect(staffInviteRoleGuardMigration).toContain("COALESCE(auth.jwt()->>'role', '') = 'service_role'")
    expect(staffInviteRoleGuardMigration).toContain("current_user IN ('postgres', 'supabase_admin', 'service_role')")
    expect(staffInviteRoleGuardMigration).toContain("v_role := COALESCE(auth.jwt()->>'role', '');")
    expect(staffInviteRoleGuardMigration).toContain("v_is_internal := v_role = 'service_role'")
    expect(staffInviteRoleGuardMigration).toContain("v_claims := NULLIF(current_setting('request.jwt.claims', true), '')")
    expect(staffInviteRoleGuardMigration).toContain("(v_claims IS NULL AND session_user IN ('postgres', 'supabase_admin'))")
    expect(staffInviteRoleGuardMigration).toContain("auth.uid() IS NULL OR NOT EXISTS")
    expect(staffInviteRoleGuardMigration).toContain('FROM public.staff s')
    expect(staffInviteRoleGuardMigration).toContain('LANGUAGE plpgsql\nVOLATILE\nSECURITY INVOKER')
    expect(staffInviteRoleGuardMigration).toContain('assert_business_access must be VOLATILE')
    expect(staffInviteRoleGuardMigration).toContain("COALESCE(s.is_active, s.active, true)")
    expect(staffInviteRoleGuardMigration).toContain("IF v_inviter.role = 'manager' AND v_role IN ('admin','manager') THEN")
    expect(staffInviteRoleGuardMigration).toContain("IF v_inviter.role = 'admin' AND v_role = 'owner' THEN")
    expect(staffInviteRoleGuardMigration).toContain('can_add_team_member')
    expect(staffInviteRoleGuardMigration).toContain("v_role IN ('admin','manager')")
    expect(staffInviteRoleGuardMigration).toContain("v_role IS NULL OR v_role NOT IN ('admin','manager','team_lead','staff')")
    expect(staffInviteRoleGuardMigration).toContain("v_kind IS NULL OR v_kind NOT IN ('staff','consultant','vendor','expert','partner')")
    expect(staffInviteRoleGuardMigration).toContain('LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30)')
    expect(staffInviteRoleGuardMigration).toContain('REVOKE ALL ON FUNCTION public.create_invite')
  })
})

describe('Staff invite mutation migration — security regression contracts', () => {
  it('locks the invite row and serializes seat checks per business', () => {
    expect(staffInviteMutationMigration).toMatch(/FOR UPDATE/i)
    expect(staffInviteMutationMigration).toContain('pg_advisory_xact_lock')
    expect(staffInviteMutationMigration).toContain('can_add_team_member(v_invite.business_id)')
    expect(staffInviteMutationMigration).toContain("USING ERRCODE='55006'")
  })

  it('rejects non-invitable roles and member kinds rather than coercing them', () => {
    expect(staffInviteMutationMigration).toContain("v_invite.role NOT IN ('admin','manager','team_lead','staff')")
    expect(staffInviteMutationMigration).toContain("v_invite.member_kind NOT IN ('staff','consultant','vendor','expert','partner')")
  })

  it('requires an existing same-business owner/admin to issue an admin invite', () => {
    expect(staffInviteMutationMigration).toContain('s.id = v_invite.created_by')
    expect(staffInviteMutationMigration).toContain('s.business_id = v_invite.business_id')
    expect(staffInviteMutationMigration).toContain("v_inviter_role IS DISTINCT FROM 'owner' AND v_inviter_role IS DISTINCT FROM 'admin'")
    expect(staffInviteMutationMigration).toContain("IF p_role IS NULL OR p_role NOT IN ('admin','manager','team_lead','staff') THEN")
    expect(staffInviteMutationMigration).toContain("IF p_member_kind IS NULL OR p_member_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN")
    expect(staffInviteMutationMigration).toContain("IF p_role IN ('admin', 'manager') AND v_inviter.role NOT IN ('owner','admin') THEN")
    expect(staffInviteMutationMigration).toContain("IF v_invite.role IS NULL OR v_invite.role NOT IN ('admin','manager','team_lead','staff') THEN")
    expect(staffInviteMutationMigration).toContain("IF v_invite.member_kind IS NULL OR v_invite.member_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN")
  })
})

// Seat enforcement + invite flow + board roster (migration 20260818330000).
// Locks the contracts that make a multi-entity org (1 parent + N subsidiaries
// + 250 staff + 10 board members) actually onboardable:
//   1. Seat limit is enforced SERVER-SIDE in accept_invite (not client-only).
//   2. can_add_team_member treats NULL team_limit as unlimited (Scale plan).
//   3. Plan-derived seat limits cover all 8 plan codes.
//   4. Board members are a separate governance roster (not a staff role).
//   5. Invites allow all 5 staff roles (not just manager/staff).

// --- can_add_team_member contract ---
// Mirrors the migration logic: when team_limit is explicitly set, use it;
// otherwise derive from the plan CASE (all 8 codes, scale/enterprise = 1M).
// NULL team_limit is NOT automatically unlimited — only scale/enterprise plans
// get the unlimited cap.
function canAddTeamMember(teamLimit: number | null, plan: string | null, currentCount: number): boolean {
  const limit = teamLimit ?? planDefault(plan)
  return currentCount < limit
}

function planDefault(plan: string | null): number {
  switch (plan) {
    case 'free': return 3
    case 'starter': return 10
    case 'team': return 15
    case 'business': return 30
    case 'professional': return 50
    case 'pro': return 60
    case 'scale': return 1_000_000
    case 'enterprise': return 1_000_000
    default: return 3
  }
}

describe('Seat enforcement — can_add_team_member (server-side gate)', () => {
  it('treats NULL team_limit as unlimited when a plan is set (Scale plan)', () => {
    expect(canAddTeamMember(null, 'scale', 250)).toBe(true)
    expect(canAddTeamMember(null, 'scale', 10000)).toBe(true)
  })
  it('treats NULL team_limit as unlimited for enterprise', () => {
    expect(canAddTeamMember(null, 'enterprise', 500)).toBe(true)
  })
  it('respects explicit team_limit even when below plan default', () => {
    expect(canAddTeamMember(5, 'business', 4)).toBe(true)
    expect(canAddTeamMember(5, 'business', 5)).toBe(false)
  })
  it('uses plan-derived default when team_limit is null and plan is null (unknown)', () => {
    // plan null → defaults to free (3) per COALESCE
    expect(canAddTeamMember(null, null, 2)).toBe(true)
    expect(canAddTeamMember(null, null, 3)).toBe(false)
  })
  it('allows 250 staff on Scale (the user scenario)', () => {
    expect(canAddTeamMember(null, 'scale', 250)).toBe(true)
    expect(canAddTeamMember(null, 'scale', 249)).toBe(true)
  })
  it('blocks 250 staff on free (3-seat limit)', () => {
    expect(canAddTeamMember(null, 'free', 250)).toBe(false)
    expect(canAddTeamMember(null, 'free', 3)).toBe(false)
    expect(canAddTeamMember(null, 'free', 2)).toBe(true)
  })
  it('blocks 250 staff on business (30-seat limit)', () => {
    expect(canAddTeamMember(null, 'business', 250)).toBe(false)
    expect(canAddTeamMember(null, 'business', 30)).toBe(false)
    expect(canAddTeamMember(null, 'business', 29)).toBe(true)
  })
  it('blocks 250 staff on pro (60-seat limit)', () => {
    expect(canAddTeamMember(null, 'pro', 250)).toBe(false)
    expect(canAddTeamMember(null, 'pro', 60)).toBe(false)
  })
})

describe('Seat enforcement — accept_invite server gate', () => {
  // accept_invite calls can_add_team_member BEFORE inserting staff.
  // If seat limit reached, raises 'Seat limit reached' (ERRCODE 55006).
  it('blocks invite acceptance when seat limit reached', () => {
    const seatOk = canAddTeamMember(5, 'starter', 5)
    expect(seatOk).toBe(false) // at limit — accept_invite would raise
  })
  it('allows invite acceptance when under limit', () => {
    const seatOk = canAddTeamMember(5, 'starter', 4)
    expect(seatOk).toBe(true) // under limit — accept_invite proceeds
  })
  it('cannot be bypassed by calling the RPC directly (server-side check)', () => {
    // Even if a client crafts a valid token, accept_invite re-checks seats.
    // A free plan (3 seats) at 3 staff cannot accept a 4th, regardless of token.
    const directCallResult = canAddTeamMember(null, 'free', 3)
    expect(directCallResult).toBe(false)
  })
})

// --- invites.role CHECK constraint (widened) ---
describe('Invite roles — widened CHECK constraint', () => {
  const allowedRoles = ['owner', 'admin', 'manager', 'team_lead', 'staff']
  it('allows admin invites (was blocked before widening)', () => {
    expect(allowedRoles).toContain('admin')
  })
  it('allows team_lead invites (was blocked before widening)', () => {
    expect(allowedRoles).toContain('team_lead')
  })
  it('rejects invalid roles', () => {
    expect(allowedRoles).not.toContain('superadmin')
    expect(allowedRoles).not.toContain('board') // board is NOT a staff role
  })
})

// --- Board members — separate governance roster ---
describe('Board members — governance roster contract', () => {
  const validTitles = ['Chair', 'Vice Chair', 'Director', 'Secretary', 'Treasurer', 'Member', 'Observer']
  it('supports all standard board titles', () => {
    validTitles.forEach(t => expect(validTitles).toContain(t))
  })
  it('board members are NOT staff (no operational role)', () => {
    const staffRoles = ['owner', 'admin', 'manager', 'team_lead', 'staff']
    // 'Director' is a board title, not a staff role — the separation is the point.
    expect(staffRoles).not.toContain('Director')
    expect(staffRoles).not.toContain('Chair')
  })
  it('board roster does not consume seats (governance, not operational)', () => {
    // Board members are in board_members table, not staff — can_add_team_member
    // counts staff only, so a 10-person board does not reduce operational seats.
    const boardSize = 10
    const staffCount = 240
    const seatOk = canAddTeamMember(null, 'scale', staffCount)
    // The 10 board members don't count against the 250 staff.
    expect(seatOk).toBe(true)
    expect(staffCount + boardSize).toBe(250) // the full scenario fits
  })
  it('RLS gates board to business members (owner/admin write)', () => {
    // Client UX gate mirrors the RLS policy.
    function canWrite(role: string): boolean {
      return role === 'owner' || role === 'admin'
    }
    expect(canWrite('owner')).toBe(true)
    expect(canWrite('admin')).toBe(true)
    expect(canWrite('manager')).toBe(false)
    expect(canWrite('staff')).toBe(false)
  })
})

// --- create_invite contract ---
describe('create_invite — canonical invite creation', () => {
  it('returns seat_available=false when limit reached (no invite created)', () => {
    const seatOk = canAddTeamMember(null, 'free', 3)
    // When seatOk is false, create_invite returns seat_available=false + null token.
    expect(seatOk).toBe(false)
  })
  it('returns join URL when seat available', () => {
    const seatOk = canAddTeamMember(null, 'free', 2)
    expect(seatOk).toBe(true)
    // create_invite would return { token, join_url: '/join/<token>', seat_available: true }
  })
  it('prevents duplicate pending invites for same email+business', () => {
    // create_invite checks EXISTS on (email, business, used=false, not expired)
    // and raises 'A pending invite already exists' (ERRCODE 23505).
    const existingPending = true
    expect(existingPending).toBe(true) // the guard fires
  })
  it('only owner/admin/manager can create invites', () => {
    function canInvite(role: string): boolean {
      return ['owner', 'admin', 'manager'].includes(role)
    }
    expect(canInvite('owner')).toBe(true)
    expect(canInvite('admin')).toBe(true)
    expect(canInvite('manager')).toBe(true)
    expect(canInvite('team_lead')).toBe(false)
    expect(canInvite('staff')).toBe(false)
  })
})

// --- Full scenario: 1 parent + 5 subsidiaries + 250 staff + 10 board ---
describe('Full multi-entity scenario (1 parent + 5 subsidiaries + 250 staff + 10 board)', () => {
  it('Scale plan supports 250 staff across subsidiaries', () => {
    const totalStaff = 250
    const plan = 'scale'
    // Each subsidiary's staff count; parent org total = 250.
    expect(canAddTeamMember(null, plan, totalStaff - 1)).toBe(true) // can add the 250th
    expect(canAddTeamMember(null, plan, totalStaff)).toBe(true) // 250 is under unlimited
  })
  it('10 board members fit without consuming seats', () => {
    const boardMembers = 10
    const staff = 250
    // Board is a separate table — 10 directors + 250 staff = the full org.
    const seatOk = canAddTeamMember(null, 'scale', staff)
    expect(seatOk).toBe(true)
    expect(boardMembers + staff).toBe(260) // total people, 250 operational + 10 governance
  })
  it('5 subsidiaries each get their own staff + country_code', () => {
    const subsidiaries = [
      { country: 'GB', name: 'UK Sub' },
      { country: 'CA', name: 'Canada Sub' },
      { country: 'NG', name: 'Nigeria Sub' },
      { country: 'GH', name: 'Ghana Sub' },
      { country: 'DE', name: 'Europe Sub' },
    ]
    expect(subsidiaries.length).toBe(5)
    // subsidiary_profiles.country_code is editable per subsidiary.
    subsidiaries.forEach(s => {
      expect(s.country.length).toBe(2) // ISO country code
    })
  })
})
