/** Recovery links require an auth session, not a business-membership lookup. */
export function callbackCanProceed(
  flowType: string | null,
  membership: string,
): boolean {
  return flowType === 'recovery' || membership !== 'loading'
}
