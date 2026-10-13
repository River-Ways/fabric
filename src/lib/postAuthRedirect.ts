// Compatibility shim over the canonical post-login destination store.
//
// Two closeout changes independently introduced a "remember where the user was
// headed" helper: this module (signup/upgrade entry) and loginRedirect.ts
// (login/OAuth/MFA/onboarding). They used different storage keys and different
// safety policies, so a destination remembered by one was invisible to the
// other — an upgrade selected on the pricing page could be dropped when the
// user was routed through signup. Both now share ONE key and ONE validator so
// the selected plan/billing/currency survives every entry point exactly once.
import {
  consumePendingPostLoginDestination,
  isSafePostLoginDestination,
  persistPendingPostLoginDestination,
} from './loginRedirect'

/** Only internal destinations that are part of the authenticated journey. */
export function isSafePostAuthRedirect(value: string | null | undefined): value is string {
  return isSafePostLoginDestination(value)
}

export function rememberPostAuthRedirect(value: string | null | undefined): void {
  // Only overwrite when there is a genuinely safe destination to remember;
  // a null value must not clear a destination stored by an earlier step.
  if (isSafePostLoginDestination(value)) persistPendingPostLoginDestination(value)
}

export function clearPostAuthRedirect(): void {
  persistPendingPostLoginDestination(null)
}

export function consumePostAuthRedirect(fallback = '/app'): string {
  return consumePendingPostLoginDestination() ?? fallback
}
