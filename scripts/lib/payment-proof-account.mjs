const RESERVED_DOMAINS = ['example.com', 'example.org', 'example.net', 'localhost', 'test', 'invalid']

export function validatePaymentProofAccount(emailInput, passwordInput) {
  const email = typeof emailInput === 'string' ? emailInput.trim() : ''
  const password = typeof passwordInput === 'string' ? passwordInput : ''
  const at = email.lastIndexOf('@')
  const domain = at > 0 ? email.slice(at + 1).toLowerCase() : ''
  if (!email || !password || at <= 0 || !domain) {
    throw new Error('Set E2E_EMAIL and E2E_PASSWORD for an existing production E2E account; this runner never creates or deletes production users')
  }
  if (RESERVED_DOMAINS.some((reserved) => domain === reserved || domain.endsWith(`.${reserved}`))) {
    throw new Error('A real controlled mailbox is required; reserved example/test domains are not accepted for production payment proof')
  }
  return { email, password }
}

export function assertPaymentProofCheckoutAuthorization(reference, acknowledgement) {
  if (!String(reference || '').trim() && acknowledgement !== '1') {
    throw new Error('A new live checkout requires PRODUCTION_PAYMENT_ACKNOWLEDGED=1 after confirming you intend to create a production checkout; a charge occurs only if you complete the provider checkout')
  }
}
