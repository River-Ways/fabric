function dateParts(date: Date): { year: number; month: number; day: number } {
  return { year: date.getFullYear(), month: date.getMonth() + 1, day: date.getDate() }
}

function zonedMidnightUtc(year: number, month: number, day: number, timeZone: string): Date {
  const targetWallTime = Date.UTC(year, month - 1, day, 0, 0, 0)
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

  let candidate = new Date(targetWallTime)
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const parts = Object.fromEntries(
      formatter.formatToParts(candidate)
        .filter((part) => part.type !== 'literal')
        .map((part) => [part.type, Number(part.value)]),
    ) as Record<string, number>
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
  return \`\${year}-\${String(month).padStart(2, '0')}-\${String(day).padStart(2, '0')}\`
}

/**
 * Return a half-open UTC interval for the selected calendar day in the
 * business's IANA timezone. The interval naturally accounts for DST days.
 */
export function getBusinessDayBounds(
  date: Date,
  timezone?: string | null,
): { start: Date; end: Date } {
  let resolvedTimezone = (timezone ?? '').trim() || 'Africa/Lagos'
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: resolvedTimezone })
  } catch {
    resolvedTimezone = 'Africa/Lagos'
  }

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
