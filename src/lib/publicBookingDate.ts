function dateParts(date: Date): { year: number; month: number; day: number } {
  return { year: date.getFullYear(), month: date.getMonth() + 1, day: date.getDate() }
}

function getValidTimezone(timezone?: string | null): string {
  const candidate = (timezone ?? '').trim() || 'Africa/Lagos'
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: candidate })
    return candidate
  } catch {
    return 'Africa/Lagos'
  }
}

function getZonedParts(date: Date, timeZone: string): Record<string, number> {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  })
  return Object.fromEntries(
    formatter.formatToParts(date)
      .filter((part) => part.type !== 'literal')
      .map((part) => [part.type, Number(part.value)]),
  ) as Record<string, number>
}

function zonedMidnightUtc(year: number, month: number, day: number, timeZone: string): Date {
  const targetWallTime = Date.UTC(year, month - 1, day, 0, 0, 0)
  let candidate = new Date(targetWallTime)

  for (let attempt = 0; attempt < 4; attempt += 1) {
    const parts = getZonedParts(candidate, timeZone)
    const representedWallTime = Date.UTC(
      parts.year, parts.month - 1, parts.day,
      parts.hour, parts.minute, parts.second,
    )
    const correction = targetWallTime - representedWallTime
    if (correction === 0) return candidate
    candidate = new Date(candidate.getTime() + correction)
  }

  return candidate
}

/** Preserve the calendar day selected in the date picker, independent of UTC. */
export function formatLocalBookingDate(date: Date): string {
  const { year, month, day } = dateParts(date)
  return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`
}

/**
 * Convert a business-local wall-clock time to UTC. Returns null for invalid
 * times, including local times skipped by a daylight-saving transition.
 */
export function getBusinessDateTime(
  date: Date,
  time: string,
  timezone?: string | null,
): Date | null {
  const match = /^(?:([01]\\d|2[0-3])):([0-5]\\d)$/.exec(time)
  if (!match) return null

  const { year, month, day } = dateParts(date)
  const hour = Number(match[1])
  const minute = Number(match[2])
  const targetWallTime = Date.UTC(year, month - 1, day, hour, minute, 0)
  const resolvedTimezone = getValidTimezone(timezone)
  let candidate = new Date(targetWallTime)

  for (let attempt = 0; attempt < 4; attempt += 1) {
    const parts = getZonedParts(candidate, resolvedTimezone)
    const representedWallTime = Date.UTC(
      parts.year, parts.month - 1, parts.day,
      parts.hour, parts.minute, parts.second,
    )
    const correction = targetWallTime - representedWallTime
    if (correction === 0) {
      return parts.year === year && parts.month === month && parts.day === day &&
        parts.hour === hour && parts.minute === minute
        ? candidate
        : null
    }
    candidate = new Date(candidate.getTime() + correction)
  }

  const finalParts = getZonedParts(candidate, resolvedTimezone)
  return finalParts.year === year && finalParts.month === month && finalParts.day === day &&
    finalParts.hour === hour && finalParts.minute === minute
    ? candidate
    : null
}

/**
 * Return a half-open UTC interval for the selected calendar day in the
 * business's IANA timezone. The interval naturally accounts for DST days.
 */
export function getBusinessDayBounds(
  date: Date,
  timezone?: string | null,
): { start: Date; end: Date } {
  const resolvedTimezone = getValidTimezone(timezone)
  const { year, month, day } = dateParts(date)
  const nextDay = new Date(Date.UTC(year, month - 1, day + 1))
  return {
    start: zonedMidnightUtc(year, month, day, resolvedTimezone),
    end: zonedMidnightUtc(
      nextDay.getUTCFullYear(),
      nextDay.getUTCMonth() + 1,
      nextDay.getUTCDate(),
      resolvedTimezone,
    ),
  }
}
