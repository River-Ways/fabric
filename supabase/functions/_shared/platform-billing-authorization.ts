/**
 * Fail-closed authorization helper for operations that mutate Avenize-wide
 * billing configuration. Call with a Supabase client carrying the verified
 * requester's JWT, never the service-role client.
 */
export interface PlatformAdminRpcClient {
  rpc(name: 'is_platform_admin' ): PromiseLike<{ data: unknown; error: unknown | null }>
}

export async function hasPlatformAdminAuthorization(
  userClient: PlatformAdminRpcClient,
): Promise<boolean> {
  try {
    const { data, error } = await userClient.rpc('is_platform_admin')
    return !error && data === true
  } catch {
    return false
  }
}
