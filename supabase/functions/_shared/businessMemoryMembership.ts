export type BusinessMemoryMembershipRow = {
  business_id?: unknown
  active?: boolean | null
  is_active?: boolean | null
}

export type BusinessMemoryMembershipResolution =
  | { businessId: string; status?: never }
  | { error: 'NO_ACTIVE_MEMBERSHIP' | 'BUSINESS_SELECTION_REQUIRED'; status: 403 | 409 }

/**
 * Business Memory currently has no selected-business request contract.
 * Fail closed rather than allowing PostgREST row order to choose a tenant.
 */
export function resolveSingleBusinessMembership(
  rows: unknown,
): BusinessMemoryMembershipResolution {
  if (!Array.isArray(rows)) {
    return { error: 'NO_ACTIVE_MEMBERSHIP', status: 403 }
  }

  const activeRows = (rows as BusinessMemoryMembershipRow[]).filter((row) =>
    typeof row?.business_id === 'string'
      && row.business_id.length > 0
      && row.active !== false
      && row.is_active !== false
  )

  if (activeRows.length === 0) {
    return { error: 'NO_ACTIVE_MEMBERSHIP', status: 403 }
  }
  if (activeRows.length !== 1) {
    return { error: 'BUSINESS_SELECTION_REQUIRED', status: 409 }
  }

  return { businessId: activeRows[0].business_id as string }
}
