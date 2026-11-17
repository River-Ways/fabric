/** Resolve the selected subsidiary only from the authenticated user's server-authorized business list. */
export async function resolveSarahBusinessContext(client: any, userId: string, requestedBusinessId?: unknown) {
  const { data: memberships, error: membershipError } = await client.rpc('get_current_accessible_businesses')
  if (membershipError) throw membershipError
  const accessible = Array.isArray(memberships) ? memberships : []
  const requested = typeof requestedBusinessId === 'string' && requestedBusinessId.trim()
    ? requestedBusinessId.trim()
    : null
  const businessId = requested ?? accessible[0]?.business_id ?? null
  if (!businessId || !accessible.some((row: any) => row.business_id === businessId)) {
    throw new Error('The selected business is not accessible to this account.')
  }
  const { data: staff, error: staffError } = await client
    .from('staff')
    .select('id,business_id')
    .eq('user_id', userId)
    .eq('is_active', true)
    .limit(1)
    .maybeSingle()
  if (staffError) throw staffError
  if (!staff?.id) throw new Error('No active staff identity is available.')
  return { businessId, staff }
}
