// Public contact address used when the enquiry form cannot take a submission.
//
// Deliberately empty unless configured. A fallback that points at a mailbox
// nobody monitors is worse than no fallback: the visitor believes they have
// reached us and the enquiry is lost either way. The address is set through
// VITE_SALES_EMAIL once the mailbox (or forwarding rule) actually exists.
const EMAIL_PATTERN = /^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/

export function resolveSalesEmail(raw: string | null | undefined): string | null {
  const value = (raw ?? '').trim()
  if (!value) return null
  return EMAIL_PATTERN.test(value) ? value : null
}

export const SALES_EMAIL = resolveSalesEmail(import.meta.env.VITE_SALES_EMAIL as string | undefined)

export function salesMailto(subject = 'Avenize enquiry'): string | null {
  if (!SALES_EMAIL) return null
  return `mailto:${SALES_EMAIL}?subject=${encodeURIComponent(subject)}`
}

/** True when the failure means the intake function is not deployed. */
export function isIntakeUnavailable(message: string): boolean {
  return /PGRST202|schema cache|could not find the function|function .* does not exist/i.test(message)
}
