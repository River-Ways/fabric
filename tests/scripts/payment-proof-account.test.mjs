import test from 'node:test'
import assert from 'node:assert/strict'
import { validatePaymentProofAccount, assertPaymentProofCheckoutAuthorization } from '../../scripts/lib/payment-proof-account.mjs'

test('requires credentials for an already-provisioned production business account', () => {
  assert.throws(
    () => validatePaymentProofAccount('', ''),
    /existing production E2E account.*never creates or deletes production users/i,
  )
})

test('rejects reserved example and test domains for production payment proof', () => {
  for (const email of ['e2e@example.com', 'owner@example.org', 'qa@avenize.test', 'qa@localhost']) {
    assert.throws(() => validatePaymentProofAccount(email, 'Strong-password-123!'), /real controlled mailbox/i)
  }
})

test('accepts a controlled real mailbox with credentials', () => {
  assert.deepEqual(
    validatePaymentProofAccount('billing-proof@avenize.com', 'Strong-password-123!'),
    { email: 'billing-proof@avenize.com', password: 'Strong-password-123!' },
  )
})

test('requires an explicit acknowledgement before creating a new live checkout', () => {
  assert.throws(
    () => assertPaymentProofCheckoutAuthorization('', ''),
    /live checkout.*PRODUCTION_PAYMENT_ACKNOWLEDGED=1.*charge occurs only if you complete/i,
  )
  assert.doesNotThrow(() => assertPaymentProofCheckoutAuthorization('', '1'))
  assert.doesNotThrow(() => assertPaymentProofCheckoutAuthorization('existing-reference', ''))
})
