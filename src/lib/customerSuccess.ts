export type RenewalAccount = {
  id: string
  renewal_date: string | null
  lifecycle_stage: string
}

export type FollowUpAccount = {
  next_touch_at: string | null
}

/** Return active customer renewals due within the selected window. */
export function getUpcomingRenewals<T extends RenewalAccount>(
  accounts: T[],
  now = Date.now(),
  horizonDays = 45,
): T[] {
  return accounts
    .filter(account => {
      if (!account.renewal_date || account.lifecycle_stage === 'churned') return false
      const renewalAt = Date.parse(`${account.renewal_date}T00:00:00Z`)
      if (!Number.isFinite(renewalAt)) return false
      const days = Math.ceil((renewalAt - now) / 86_400_000)
      return days >= 0 && days <= horizonDays
    })
    .sort((a, b) => Date.parse(a.renewal_date!) - Date.parse(b.renewal_date!))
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

/** Return whole days until a renewal. Invalid dates return null. */
export function daysUntilRenewal(renewalDate: string, now = Date.now()): number | null {
  const renewalAt = Date.parse(`${renewalDate}T00:00:00Z`)
  if (!Number.isFinite(renewalAt)) return null
  return Math.max(0, Math.ceil((renewalAt - now) / 86_400_000))
}
