import { assertEquals } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { adjudicateSarahEvidence } from './sarah-adjudication.ts'

const plan:any={nodes:[{id:'delegate',verification:'specialist returns evidence for every material claim'}]}

Deno.test('Sarah blocks unsupported specialist claims',()=>{
  const result=adjudicateSarahEvidence(plan,{specialist:'finance',objective:'check finance',findings:['unknown'],evidence:[],limitations:['No verified data'],verified:false})
  assertEquals(result.status,'blocked')
  assertEquals(result.claims.length,0)
})

Deno.test('Sarah marks uncertain evidence partially verified',()=>{
  const result=adjudicateSarahEvidence(plan,{specialist:'finance',objective:'check finance',findings:['Finance read completed.'],evidence:[{source:'payments',metric:'recent payment count',value:3,observedAt:new Date().toISOString(),confidence:'high',uncertainty:'Limited to returned records.'}],limitations:[],verified:true})
  assertEquals(result.status,'partially_verified')
  assertEquals(result.evidence.length,1)
})

Deno.test('Sarah verifies complete high-confidence evidence',()=>{
  const result=adjudicateSarahEvidence(plan,{specialist:'finance',objective:'check finance',findings:['Finance read completed.'],evidence:[{source:'payments',metric:'recent payment count',value:3,observedAt:new Date().toISOString(),confidence:'high'}],limitations:[],verified:true})
  assertEquals(result.status,'verified')
  assertEquals(result.claims.length,1)
})
