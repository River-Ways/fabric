import { assertEquals } from './test_assert.ts'
import { createSarahDelegationPacket, routeSarahSpecialist } from './sarah-specialists.ts'

Deno.test('routes finance questions to finance specialist', () => {
  assertEquals(routeSarahSpecialist('Why is cash flow falling?'), 'finance')
})

Deno.test('routes sales questions to sales specialist', () => {
  assertEquals(routeSarahSpecialist('Why are our leads not converting?'), 'sales')
})

Deno.test('routes customer problems to customer service specialist', () => {
  assertEquals(routeSarahSpecialist('Help resolve this customer complaint'), 'customer-service')
})

Deno.test('delegation packet forbids direct state changes', () => {
  const packet = createSarahDelegationPacket('finance', 'Investigate cash flow')
  assertEquals(packet.forbiddenActions.includes('execute state changes directly'), true)
  assertEquals(packet.evidenceRequired.length > 0, true)
})
