export type ActiveStaffMembership = {
  id: string
  business_id: string
  role: string
  active: boolean
  is_active: boolean
  membershipCount: number
}

export type ActiveBusinessResolution =
  | { membership: ActiveStaffMembership; error?: never; status?: never }
  | { membership?: never; error: string; status: 400 | 403 | 409 | 500 }

/**
 * Resolve exactly one active direct staff membership for the business selected
 * by the user. Never infer a business by taking the first membership row.
 *
 * The direct staff row is required by the Sarah action RPCs, which bind
 * requester/approver identity to staff.id in the target business.
 */
export async function resolveActiveStaffMembership(
  client: any,
  userId: string,
  requestedBusinessId: unknown,
): Promise<ActiveBusinessResolution> {
  const { data: rows, error } = await client
    .from('staff')
    .select('id,business_id,role,active,is_active')
    .eq('user_id', userId)
    .eq('active', true)
    .eq('is_active', true)

  if (error) {
    console.error('[active-business:membership]', error)
    return { error: 'Unable to resolve active business membership.', status: 500 }
  }

  const memberships = (Array.isArray(rows) ? rows : []) as ActiveStaffMembership[]
  if (!memberships.length) {
    return { error: 'An active business membership is required.', status: 403 }
  }

  let businessId: string
  if (requestedBusinessId === undefined || requestedBusinessId === null || requestedBusinessId === '') {
    if (memberships.length !== 1) {
      return {
        error: 'Select an active business before using this operation.',
        status: 409,
      }
    }
    businessId = memberships[0].business_id
  } else {
    if (typeof requestedBusinessId !== 'string'
      || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestedBusinessId)) {
      return { error: 'business_id is invalid.', status: 400 }
    }
    businessId = requestedBusinessId
  }

  const matches = memberships.filter(row => row.business_id === businessId)
  if (matches.length === 0) {
    return { error: 'You do not have an active membership in the selected business.', status: 403 }
  }
  if (matches.length > 1) {
    return { error: 'Multiple active staff memberships exist for this business; access is blocked pending reconciliation.', status: 409 }
  }

  return { membership: { ...matches[0], membershipCount: memberships.length } }
}
