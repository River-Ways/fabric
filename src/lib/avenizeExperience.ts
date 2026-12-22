import type { Staff, UserRole, MemberKind } from './AuthContext'
import type { ComplexityLevel } from './useExperienceContext'

export type ExperiencePersona =
  | 'business_owner'
  | 'business_administrator'
  | 'people_manager'
  | 'team_member'
  | 'external_collaborator'

export type ExperienceDensity = 'comfortable' | 'balanced' | 'compact'

export interface AvenizeExperienceProfile {
  persona: ExperiencePersona
  personaLabel: string
  role: UserRole | null
  memberKind: MemberKind | null
  density: ExperienceDensity
  onboarding: 'getting_started' | 'established' | 'unknown'
}

const EXTERNAL_MEMBER_KINDS: MemberKind[] = ['consultant', 'vendor', 'expert', 'partner']

export function deriveExperiencePersona(staff: Pick<Staff, 'role' | 'active_role' | 'member_kind' | 'onboarding_completed'> | null): AvenizeExperienceProfile {
  const role = staff?.active_role ?? staff?.role ?? null
  const memberKind = staff?.member_kind ?? null

  let persona: ExperiencePersona = 'team_member'
  if (memberKind && EXTERNAL_MEMBER_KINDS.includes(memberKind)) {
    persona = 'external_collaborator'
  } else if (role === 'owner') {
    persona = 'business_owner'
  } else if (role === 'admin') {
    persona = 'business_administrator'
  } else if (role === 'manager' || role === 'team_lead') {
    persona = 'people_manager'
  }

  const personaLabels: Record<ExperiencePersona, string> = {
    business_owner: 'Business owner',
    business_administrator: 'Business administrator',
    people_manager: 'People manager',
    team_member: 'Team member',
    external_collaborator: memberKind === 'vendor' ? 'Vendor' : memberKind === 'consultant' ? 'Consultant' : memberKind === 'expert' ? 'Expert' : 'Partner',
  }

  return {
    persona,
    personaLabel: personaLabels[persona],
    role,
    memberKind,
    density: 'comfortable',
    onboarding: staff?.onboarding_completed === true
      ? 'established'
      : staff?.onboarding_completed === false
        ? 'getting_started'
        : 'unknown',
  }
}

export function deriveExperienceDensity(complexity: ComplexityLevel): ExperienceDensity {
  if (complexity === 'enterprise') return 'compact'
  if (complexity === 'mid') return 'balanced'
  return 'comfortable'
}
