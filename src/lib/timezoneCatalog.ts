const FALLBACK_TIME_ZONES = [
  'UTC',
  'Africa/Abidjan', 'Africa/Accra', 'Africa/Addis_Ababa', 'Africa/Cairo',
  'Africa/Casablanca', 'Africa/Johannesburg', 'Africa/Lagos', 'Africa/Nairobi',
  'America/Anchorage', 'America/Bogota', 'America/Chicago', 'America/Denver',
  'America/Los_Angeles', 'America/Mexico_City', 'America/New_York',
  'America/Sao_Paulo', 'America/Toronto', 'America/Vancouver',
  'Asia/Amman', 'Asia/Dubai', 'Asia/Hong_Kong', 'Asia/Jakarta',
  'Asia/Jerusalem', 'Asia/Karachi', 'Asia/Kolkata', 'Asia/Riyadh',
  'Asia/Seoul', 'Asia/Shanghai', 'Asia/Singapore', 'Asia/Tokyo',
  'Australia/Adelaide', 'Australia/Brisbane', 'Australia/Melbourne',
  'Australia/Perth', 'Australia/Sydney',
  'Europe/Amsterdam', 'Europe/Berlin', 'Europe/Dublin', 'Europe/London',
  'Europe/Paris', 'Europe/Rome', 'Europe/Stockholm', 'Europe/Zurich',
  'Pacific/Auckland', 'Pacific/Honolulu',
]

type IntlWithTimeZones = typeof Intl & {
  supportedValuesOf?: (key: 'timeZone') => string[]
}

/** Returns the browser's complete IANA time-zone list, with a portable fallback. */
export function getSupportedTimeZones(): string[] {
  try {
    const nativeZones = (Intl as IntlWithTimeZones).supportedValuesOf?.('timeZone') ?? []
    return [...new Set([...FALLBACK_TIME_ZONES, ...nativeZones])].sort((a, b) => a.localeCompare(b))
  } catch {
    return [...FALLBACK_TIME_ZONES].sort((a, b) => a.localeCompare(b))
  }
}

export function groupTimeZones(timeZones: readonly string[]): Record<string, string[]> {
  return timeZones.reduce<Record<string, string[]>>((groups, zone) => {
    const region = zone.includes('/') ? zone.split('/')[0] : 'Other'
    ;(groups[region] ??= []).push(zone)
    return groups
  }, {})
}

export function formatTimeZoneLabel(zone: string): string {
  return zone.replace(/_/g, ' ').replace(/\//g, ' / ')
}
