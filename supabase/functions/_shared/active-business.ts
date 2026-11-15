export type ActiveStaffMembership = {
  id: string | null
  business_id: string
  role: string
  active: boolean
  is_active: boolean
  membershipCount: number
  access_reason: string
  hasDirectStaffMembership: boolean
}

export type ActiveBusinessResolution =
  | { membership: ActiveStaffMembership; error?: never; status?: never }
  | { membership?: never; error: string; status: 400 | 403 | 409 | 500 }

/**
 * Resolve the user's explicitly selected business against the server-owned
 * accessible-business resolver. A direct staff row is attached when present.
 * Never infer a business by taking the first membership row.
 *
 * Sarah action RPCs still require a direct staff.id in the selected business;
 * read-only Sarah flows can use an organization-scope membership without
 * pretending that a direct staff row exists.
 */
export async function resolveActiveStaffMembership(
  client: any,
  userId: string,
  requestedBusinessId: unknown,
): Promise<ActiveBusinessResolution> {
  const { data: accessibleRows, error: accessError } = await client.rpc('get_current_accessible_businesses')
  if (accessError) {
    console.error('[active-business:accessible]', accessError)
    return { error: 'Unable to resolve accessible businesses.', status: 500 }
  }

  const accessibleByBusiness = new Map<string, any>()
  if (Array.isArray(accessibleRows)) {
    for (const row of accessibleRows) {
      const key = String(row.business_id)
      const current = accessibleByBusiness.get(key)
      // When direct and organization scope both cover the same business,
      // preserve organization-scope metadata instead of whichever UNION row
      // happens to arrive last. This keeps the selected scope deterministic.
      if (!current || (row.access_reason === 'organization_scope' && current.access_reason !== 'organization_scope')) {
        accessibleByBusiness.set(key, row)
      }
    }
  }
  const accessible = [...accessibleByBusiness.values()]
  if (!accessible.length) {
    return { error: 'An active business membership is required.', status: 403 }
  }

  let businessId: string
  if (requestedBusinessId === undefined || requestedBusinessId === null || requestedBusinessId === '') {
    if (accessible.length !== 1) {
      return {
        error: 'Select an active business before using this operation.',
        status: 409,
      }
    }
    businessId = accessible[0].business_id
  } else {
    if (typeof requestedBusinessId !== 'string'
      || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestedBusinessId)) {
      return { error: 'business_id is invalid.', status: 400 }
    }
    businessId = requestedBusinessId
  }

  const selected = accessible.find((row: any) => row.business_id === businessId)
  if (!selected) {
    return { error: 'You do not have access to the selected business.', status: 403 }
  }

  const { data: staffRows, error: staffError } = await client
    .from('staff')
    .select('id,business_id,role,active,is_active')
    .eq('user_id', userId)
    .eq('business_id', businessId)

  if (staffError) {
    console.error('[active-business:staff]', staffError)
    return { error: 'Unable to resolve the selected business membership.', status: 500 }
  }

  // Match the database's COALESCE(flag, true) contract: legacy NULL
  // active flags remain active unless either flag is explicitly false.
  const directRows = (Array.isArray(staffRows) ? staffRows : [])
    .filter((row: any) => row.active !== false && row.is_active !== false)
  if (directRows.length > 1) {
    return { error: 'Multiple active staff memberships exist for this business; access is blocked pending reconciliation.', status: 409 }
  }

  const direct = directRows[0] ?? null
  return {
    membership: {
      id: direct?.id ?? null,
      business_id: businessId,
      role: direct?.role ?? selected.access_role,
      active: direct?.active ?? true,
      is_active: direct?.is_active ?? true,
      membershipCount: accessible.length,
      access_reason: selected.access_reason ?? 'accessible_business',
      hasDirectStaffMembership: Boolean(direct),
    },
  }
}

/** True only when the selected business has one resolved direct staff actor. */
export function hasDirectStaffIdentity(
  membership: ActiveStaffMembership | null | undefined,
): membership is ActiveStaffMembership & { id: string; hasDirectStaffMembership: true } {
  return Boolean(membership?.id && membership.hasDirectStaffMembership)
}
