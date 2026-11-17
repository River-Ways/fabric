/** Resolve the selected subsidiary only from the authenticated user's server-authorized business list. */
export async function resolveSarahBusinessContext(client: any, userId: string, requestedBusinessId?: unknown, requireStaffMembership = false) {
  const { data: memberships, error: membershipError } = await client.rpc('get_current_accessible_businesses')
  if (membershipError) throw membershipError
  const accessible = Array.isArray(memberships) ? memberships : []
  const { data: staff, error: staffError } = await client
    .from('staff')
    .select('id,business_id')
    .eq('user_id', userId)
    .eq('is_active', true)
    .limit(1)
    .maybeSingle()
  if (staffError) throw staffError
  if (!staff?.id || !staff.business_id) throw new Error('No active staff identity is available.')
  const requested = typeof requestedBusinessId === 'string' && requestedBusinessId.trim()
    ? requestedBusinessId.trim()
    : null
  const businessId = requested ?? staff.business_id
  if (!accessible.some((row: any) => row.business_id === businessId)) {
    throw new Error('The selected business is not accessible to this account.')
  }
  if (requireStaffMembership && staff.business_id !== businessId) {
    const { data: targetStaff, error: targetStaffError } = await client
      .from('staff')
      .select('id,business_id')
      .eq('user_id', userId)
      .eq('business_id', businessId)
      .eq('is_active', true)
      .maybeSingle()
    if (targetStaffError) throw targetStaffError
    if (!targetStaff?.id) throw new Error('An active staff membership in the selected business is required for this action.')
    return { businessId, staff: targetStaff }
  }
  return { businessId, staff }
}
