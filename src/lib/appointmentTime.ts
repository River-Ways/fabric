/** Date/time helpers for appointment slots expressed in the business timezone. */

function parseDateParts(date: string): [number, number, number] {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date)
  if (!match) throw new Error('Invalid appointment date')
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const check = new Date(Date.UTC(year, month - 1, day))
  if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) {
    throw new Error('Invalid appointment date')
  }
  return [year, month, day]
}

function parseTimeParts(time: string): [number, number] {
  const match = /^(\d{2}):(\d{2})$/.exec(time)
  if (!match) throw new Error('Invalid appointment time')
  const hour = Number(match[1])
  const minute = Number(match[2])
  if (hour > 23 || minute > 59) throw new Error('Invalid appointment time')
  return [hour, minute]
}

function partsInTimeZone(date: Date, timeZone: string): Record<string, number> {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(date)
  return Object.fromEntries(
    parts.filter(part => part.type !== 'literal').map(part => [part.type, Number(part.value)])
  )
}

export function dateStringInTimeZone(date: Date, timeZone: string): string {
  const parts = partsInTimeZone(date, timeZone)
  return `${String(parts.year).padStart(4, '0')}-${String(parts.month).padStart(2, '0')}-${String(parts.day).padStart(2, '0')}`
}

export function localDateString(date: Date): string {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
}

export function addDaysToDateString(date: string, days: number): string {
  const [year, month, day] = parseDateParts(date)
  const next = new Date(Date.UTC(year, month - 1, day + days))
  return `${next.getUTCFullYear()}-${String(next.getUTCMonth() + 1).padStart(2, '0')}-${String(next.getUTCDate()).padStart(2, '0')}`
}

/** Convert a business-local wall-clock date/time to an absolute UTC instant. */
export function businessDateTimeToUtc(date: string, time: string, timeZone: string): Date {
  const [year, month, day] = parseDateParts(date)
  const [hour, minute] = parseTimeParts(time)
  const target = Date.UTC(year, month - 1, day, hour, minute)

  // Resolve the zone offset iteratively. Appointment hours are daytime, so
  // DST gaps/overlaps at the overnight transition do not occur for valid slots.
  let candidate = target
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const observed = partsInTimeZone(new Date(candidate), timeZone)
    const represented = Date.UTC(
      observed.year, observed.month - 1, observed.day,
      observed.hour, observed.minute, observed.second
    )
    const correction = represented - target
    if (correction === 0) break
    candidate -= correction
  }

  const result = new Date(candidate)
  const resolved = partsInTimeZone(result, timeZone)
  if (
    resolved.year !== year || resolved.month !== month || resolved.day !== day ||
    resolved.hour !== hour || resolved.minute !== minute
  ) {
    throw new Error('Appointment time does not exist in the business timezone')
  }
  return result
}

/** A local Date used only as a date-picker/calendar cell for a YYYY-MM-DD key. */
export function dateStringToCalendarDate(date: string): Date {
  const [year, month, day] = parseDateParts(date)
  return new Date(year, month - 1, day, 12)
}
