/**
 * Compare an internal secret supplied through a designated HTTP header.
 * Intentionally never reads URL/query parameters.
 */
export function hasValidSecretHeader(
  headers: Headers,
  headerName: string,
  configuredSecret: string | null | undefined,
): boolean {
  if (!configuredSecret) return false
  const supplied = headers.get(headerName)
  if (!supplied || supplied.length !== configuredSecret.length) return false
  let difference = 0
  for (let i = 0; i < supplied.length; i++) {
    difference |= supplied.charCodeAt(i) ^ configuredSecret.charCodeAt(i)
  }
  return difference === 0
}
