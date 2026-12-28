import { createSarahDelegationPacket, routeSarahSpecialist, type SarahSpecialist } from './sarah-specialists.ts'
import type { SarahSkill } from './sarah-skill-routing.ts'
export type SarahRunMode='answer'|'investigate'|'execute'|'support'
export type SarahRisk='low'|'medium'|'high'|'critical'
export type SarahNodeStatus='pending'|'running'|'verified'|'partially_verified'|'blocked'|'failed'|'not_executed'
export type SarahContext={businessId:string;userId:string;question:string;permissions?:string[];hasLiveData:boolean;dataSignals?:string[];memoryContext?:string[];skill?:SarahSkill}
export type SarahPlanNode={id:string;objective:string;inputs:string[];output:string;risk:SarahRisk;requiresApproval:boolean;dependsOn:string[];verification:string;specialist?:SarahSpecialist}
export type SarahPlan={runId:string;mode:SarahRunMode;objective:string;specialist:SarahSpecialist;delegation:ReturnType<typeof createSarahDelegationPacket>;nodes:SarahPlanNode[];approvalRequired:boolean;policy:string;memoryContext:string[];skill?:SarahSkill}
const id=()=>`sarah_${crypto.randomUUID()}`;const hasAny=(v:string,t:string[])=>t.some(x=>v.includes(x))
export function createSarahPlan(ctx:SarahContext):SarahPlan{
 const q=ctx.question.toLowerCase(),specialist=routeSarahSpecialist(ctx.question),delegation=createSarahDelegationPacket(specialist,ctx.question)
 const explicitConsequential=/\b(delete|deleting|remove|removing|archive|cancel|cancelling|canceling|refund|refunding|pay|paying|transfer|transferring|approve|approving|reject|rejecting|change permission|permissions?|disable|disabling|deactivate|revoke|terminate|close deal|move deal|update deal|send externally|email externally|publish|sign|commit)\b/i.test(q)
 const isSupport=specialist==='customer-service'||hasAny(q,['customer','support','ticket']),isInvestigation=hasAny(q,['why','risk','problem','fall','dropped','declined','investigate','what is happening']),isAction=hasAny(q,['create','send','update','assign','approve','close','refund','schedule','change','fix'])||explicitConsequential
 const mode:SarahRunMode=isAction?'execute':isSupport?'support':isInvestigation?'investigate':'answer'
 const financial=/\b(pay|paying|payment|refund|refunding|transfer|transferring|invoice|invoicing|charge|salary|payroll|purchase|purchasing|withdraw)\b/i.test(q)
 const irreversible=/\b(delete|deleting|remove permanently|purge|destroy|terminate|revoke|archive permanently)\b/i.test(q)
 const external=/\b(external|client|customer|public|customer-facing|outside the business|send to the client)\b/i.test(q)
 const requiresApproval=explicitConsequential||financial||irreversible||external
 const risk=(irreversible?'critical':financial||external?'high':requiresApproval?'medium':isAction?'medium':'low') as SarahRisk
 const nodes:SarahPlanNode[]=[
  {id:'understand',objective:'Classify the request and identify the business outcome.',inputs:['user request','user permissions','relevant memory'],output:'intent and success criteria',risk:'low',requiresApproval:false,dependsOn:[],verification:'intent is explicit and actionable'},
  {id:'check-data',objective:'Retrieve only live Avenize data required for the objective.',inputs:['intent','business context','relevant memory'],output:'facts and source references',risk:'low',requiresApproval:false,dependsOn:['understand'],verification:'facts come from an accessible Avenize system of record'},
  {id:'delegate',objective:`Delegate bounded analysis to the ${specialist} specialist using the selected skill.`,inputs:['verified intent','minimum relevant live data','authorized memory','selected skill'],output:delegation.expectedOutput,risk:'low',requiresApproval:false,dependsOn:['check-data'],verification:ctx.skill?.verification??'specialist returns evidence for every material claim',specialist}
 ]
 if(mode==='investigate')nodes.push({id:'investigate',objective:'Test explanations against live business signals.',inputs:['specialist findings','facts','metrics','relevant records'],output:'findings and evidence',risk:'low',requiresApproval:false,dependsOn:['delegate'],verification:'each material finding has supporting evidence',specialist})
 if(mode==='execute'||mode==='support'){nodes.push({id:'act',objective:mode==='support'?'Resolve the support objective using permitted Avenize actions.':'Execute the smallest permitted action that achieves the requested outcome.',inputs:['verified specialist findings','user permissions','business policy','skill contract'],output:'operation result',risk,requiresApproval:risk==='high'||risk==='critical'||Boolean(ctx.skill?.approvalRequired),dependsOn:['delegate'],verification:'system confirms the requested state change',specialist});nodes.push({id:'verify',objective:'Verify the real system state after execution.',inputs:['operation result','system of record'],output:'verification evidence',risk:'low',requiresApproval:false,dependsOn:['act'],verification:'post-action state matches the requested outcome'})}
 return{runId:id(),mode,objective:ctx.question.trim(),specialist,delegation,nodes,approvalRequired:nodes.some(n=>n.requiresApproval),policy:'Avenize-native-first; bounded delegation; skills are contracts; memory is contextual evidence only; Sarah adjudicates; evidence before completion claims',memoryContext:ctx.memoryContext??[],skill:ctx.skill}
}
export function nextRunnableNodes(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.filter(n=>{if(status[n.id]&&status[n.id]!=='pending')return false;return n.dependsOn.every(d=>status[d]==='verified'||status[d]==='partially_verified')})}
export function isPlanComplete(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.every(n=>['verified','partially_verified','not_executed'].includes(status[n.id]))}
export function hasBlockingFailure(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.some(n=>['blocked','failed'].includes(status[n.id]))}