/**
 * Return a calm, local-time greeting for the business home.
 * Accept a date so the time boundaries remain deterministic in tests.
 */
export function getDashboardGreeting(date: Date = new Date()): string {
  const hour = date.getHours()
  if (hour < 12) return 'Good morning'
  if (hour < 17) return 'Good afternoon'
  return 'Good evening'
}
