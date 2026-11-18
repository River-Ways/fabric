export type BusinessMemoryMembershipRow = {
  id?: unknown
  business_id?: unknown
  active?: boolean | null
  is_active?: boolean | null
}

export type BusinessMemoryMembershipResolution =
  | { staff: { id: string; business_id: string }; status?: never }
  | { error: 'BUSINESS_SELECTION_REQUIRED' | 'BUSINESS_NOT_ACCESSIBLE' | 'DIRECT_MEMBERSHIP_REQUIRED' | 'AMBIGUOUS_MEMBERSHIP'; status: 400 | 403 | 409 }

/**
 * Validate an explicitly selected business against the server-owned accessible
 * business resolver, then require one direct active staff row for memory writes.
 * Organization visibility alone never becomes mutation authority.
 */
export function resolveSelectedBusinessMembership(
  accessibleRows: unknown,
  staffRows: unknown,
  requestedBusinessId: unknown,
): BusinessMemoryMembershipResolution {
  if (typeof requestedBusinessId !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestedBusinessId)) {
    return { error: 'BUSINESS_SELECTION_REQUIRED', status: 400 }
  }

  if (!Array.isArray(accessibleRows) ||
      !accessibleRows.some((row) => row && typeof row === 'object' && row.business_id === requestedBusinessId)) {
    return { error: 'BUSINESS_NOT_ACCESSIBLE', status: 403 }
  }

  if (!Array.isArray(staffRows)) {
    return { error: 'DIRECT_MEMBERSHIP_REQUIRED', status: 403 }
  }

  const activeRows = (staffRows as BusinessMemoryMembershipRow[]).filter((row) =>
    row?.business_id === requestedBusinessId
      && typeof row.id === 'string'
      && row.active !== false
      && row.is_active !== false
  )

  if (activeRows.length === 0) {
    return { error: 'DIRECT_MEMBERSHIP_REQUIRED', status: 403 }
  }
  if (activeRows.length !== 1) {
    return { error: 'AMBIGUOUS_MEMBERSHIP', status: 409 }
  }

  return {
    staff: {
      id: activeRows[0].id as string,
      business_id: requestedBusinessId,
    },
  }
}
