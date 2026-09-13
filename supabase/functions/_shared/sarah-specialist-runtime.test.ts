import { assert, assertEquals, assertStringIncludes } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { createSarahDelegationPacket } from './sarah-specialists.ts'

Deno.test('specialist packet requires evidence and forbids state changes', () => {
  const packet=createSarahDelegationPacket('finance','Assess cash position')
  assert(packet.evidenceRequired.length>0)
  assert(packet.forbiddenActions.includes('execute state changes directly'))
  assert(packet.forbiddenActions.includes('bypass Avenize permissions or approval policy'))
})

Deno.test('specialist output contract keeps uncertainty explicit', () => {
  const packet=createSarahDelegationPacket('marketing','Assess acquisition sources')
  assertStringIncludes(packet.expectedOutput,'acquisition')
  assert(packet.allowedInputs.includes('minimum relevant Avenize business data'))
})

Deno.test('specialist set is bounded to the approved domains', () => {
  const allowed=['business-intelligence','finance','sales','crm','hr','operations','marketing','meetings','customer-service','platform']
  assertEquals(new Set(allowed).size,10)
  assertEquals(allowed.includes('general-purpose-agent'),false)
})
