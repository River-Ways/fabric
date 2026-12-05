export function getInitialBusinessName(userMetadata?: Record<string, unknown> | null): string {
  const value = userMetadata?.business_name
  return typeof value === 'string' ? value.trim() : ''
}
