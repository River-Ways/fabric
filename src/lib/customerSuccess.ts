export type RenewalAccount = {
  id: string
  renewal_date: string | null
  lifecycle_stage: string
}

export type FollowUpAccount = {
  next_touch_at: string | null
}

const DAY_MS = 86_400_000

function localDayNumber(date: Date): number {
  return Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / DAY_MS)
}

function renewalDayNumber(value: string): number | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
  if (!match) return null
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const timestamp = Date.UTC(year, month - 1, day)
  const parsed = new Date(timestamp)
  if (parsed.getUTCFullYear() !== year || parsed.getUTCMonth() !== month - 1 || parsed.getUTCDate() !== day) return null
  return Math.floor(timestamp / DAY_MS)
}

/** Return active customer renewals due within the selected window. */
export function getUpcomingRenewals<T extends RenewalAccount>(
  accounts: T[],
  now = Date.now(),
  horizonDays = 45,
): T[] {
  const today = localDayNumber(new Date(now))
  return accounts
    .filter(account => {
      if (!account.renewal_date || account.lifecycle_stage === 'churned') return false
      const renewalDay = renewalDayNumber(account.renewal_date)
      if (renewalDay === null) return false
      const days = renewalDay - today
      return days >= 0 && days <= horizonDays
    })
    .sort((a, b) => a.renewal_date!.localeCompare(b.renewal_date!))
}

/** Count follow-ups whose scheduled time has passed. */
export function countOverdueFollowUps<T extends FollowUpAccount>(
  accounts: T[],
  now = Date.now(),
): number {
  return accounts.filter(account => {
    if (!account.next_touch_at) return false
    const dueAt = Date.parse(account.next_touch_at)
    return Number.isFinite(dueAt) && dueAt < now
  }).length
}

/** Return whole local calendar days until a renewal. Invalid dates return null. */
export function daysUntilRenewal(renewalDate: string, now = Date.now()): number | null {
  const renewalDay = renewalDayNumber(renewalDate)
  if (renewalDay === null) return null
  return Math.max(0, renewalDay - localDayNumber(new Date(now)))
}
