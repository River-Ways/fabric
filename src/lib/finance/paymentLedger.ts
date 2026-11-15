export type PaymentDirection = 'income' | 'expense' | 'other'

type PaymentDirectionInput = {
  type?: string | null
  payment_type?: string | null
}

export function getPaymentDirection(payment: PaymentDirectionInput): PaymentDirection {
  const value = (payment.type || payment.payment_type || '').toLowerCase()
  if (value === 'income' || value === 'receive') return 'income'
  if (value === 'expense' || value === 'pay') return 'expense'
  return 'other'
}

export function isRecognizedPaymentStatus(status: string | null | undefined): boolean {
  if (status == null) return true // Preserve historical rows written before status was populated.
  return ['successful', 'completed', 'partially_refunded'].includes(status.trim().toLowerCase())
}
