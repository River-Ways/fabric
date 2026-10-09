/**
 * Resolving which contact a new deal belongs to.
 *
 * deals.contact_id has always been a foreign key, but nothing populated it, so
 * a deal and its contact were two rows that merely shared a typed-in name. The
 * CRM could not reveal a customer from a deal because there was no link to
 * follow. This module holds the matching rule as a pure function so it can be
 * tested without a database.
 *
 * The rule is deliberately conservative: email is the stable identifier, so it
 * wins; a name match is a weaker signal and is only used when there is no
 * email to match on.
 */

export interface ContactLike {
  id: string
  full_name?: string | null
  email?: string | null
}

export interface DealContactInput {
  contact_name?: string | null
  contact_email?: string | null
}

function norm(value: string | null | undefined): string {
  return (value ?? '').trim().toLowerCase()
}

/**
 * Returns the id of an existing contact that the deal input matches, or null
 * when a new contact has to be created.
 *
 * Email match beats name match. A blank input never matches: a deal with no
 * email must not silently attach to whichever existing contact also has no
 * email, which would link unrelated records.
 */
export function resolveContactId(
  input: DealContactInput,
  contacts: readonly ContactLike[],
): string | null {
  const email = norm(input.contact_email)
  if (email) {
    const byEmail = contacts.find((c) => norm(c.email) === email)
    if (byEmail) return byEmail.id
  }

  const name = norm(input.contact_name)
  if (name) {
    const byName = contacts.find((c) => norm(c.full_name) === name)
    if (byName) return byName.id
  }

  return null
}

/** True when a deal already carries a real contact link. */
export function hasLinkedContact(deal: { contact_id?: string | null }): boolean {
  return typeof deal.contact_id === 'string' && deal.contact_id.length > 0
}

/** How many deals point at one contact. Drives the contact list column. */
export function countDealsForContact(
  contactId: string,
  deals: readonly { contact_id?: string | null }[],
): number {
  return deals.filter((d) => d.contact_id === contactId).length
}
