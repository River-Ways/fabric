/** Classify a provider verification result without changing the payment ledger. */
export type VerificationState = 'success' | 'retry' | 'failed'

const TRANSIENT = new Set(['pending', 'processing', 'ongoing', 'queued'])

export function classifyPaystackVerification(status: unknown): VerificationState {
  if (status === 'success') return 'success'
  if (typeof status !== 'string' || !status || TRANSIENT.has(status)) return 'retry'
  return 'failed'
}
