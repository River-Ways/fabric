import { createSarahDelegationPacket, routeSarahSpecialist, type SarahSpecialist } from './sarah-specialists.ts'
import type { SarahSkill } from './sarah-skill-routing.ts'
export type SarahRunMode='answer'|'investigate'|'execute'|'support'
export type SarahRisk='low'|'medium'|'high'|'critical'
export type SarahNodeStatus='pending'|'running'|'verified'|'partially_verified'|'blocked'|'failed'|'not_executed'
export type SarahContext={businessId:string;userId:string;question:string;permissions?:string[];hasLiveData:boolean;dataSignals?:string[];memoryContext?:string[];skill?:SarahSkill}
export type SarahPlanNode={id:string;objective:string;inputs:string[];output:string;risk:SarahRisk;requiresApproval:boolean;dependsOn:string[];verification:string;specialist?:SarahSpecialist;action?:boolean}
export type SarahPlan={runId:string;businessId:string;mode:SarahRunMode;objective:string;specialist:SarahSpecialist;delegation:ReturnType<typeof createSarahDelegationPacket>;nodes:SarahPlanNode[];approvalRequired:boolean;policy:string;memoryContext:string[];skill?:SarahSkill}
const id=()=>`sarah_${crypto.randomUUID()}`;const hasAny=(v:string,t:string[])=>t.some(x=>v.includes(x));const riskRank:Record<SarahRisk,number>={low:0,medium:1,high:2,critical:3}
export function createSarahPlan(ctx:SarahContext):SarahPlan{
 const q=ctx.question.toLowerCase(),specialist=routeSarahSpecialist(ctx.question),delegation=createSarahDelegationPacket(specialist,ctx.question)
 const isSupport=specialist==='customer-service'||hasAny(q,['customer','support','ticket']),isInvestigation=hasAny(q,['why','risk','problem','fall','dropped','declined','investigate','what is happening']),isAction=hasAny(q,['create','send','update','assign','approve','close','refund','schedule','change','fix'])
 const mode:SarahRunMode=isAction?'execute':isSupport?'support':isInvestigation?'investigate':'answer'
 const requestedRisk=(hasAny(q,['refund','payment','approve','delete','permission','close'])?'high':isAction?'medium':'low') as SarahRisk
 const skillRisk=ctx.skill?.risk??'low'
 const risk=riskRank[skillRisk]>riskRank[requestedRisk]?skillRisk:requestedRisk
 const nodes:SarahPlanNode[]=[
  {id:'understand',objective:'Classify the request and identify the business outcome.',inputs:['user request','user permissions','relevant memory'],output:'intent and success criteria',risk:'low',requiresApproval:false,dependsOn:[],verification:'intent is explicit and actionable'},
  {id:'check-data',objective:'Retrieve only live Avenize data required for the objective.',inputs:['intent','business context','relevant memory'],output:'facts and source references',risk:'low',requiresApproval:false,dependsOn:['understand'],verification:'facts come from an accessible Avenize system of record'},
  {id:'delegate',objective:`Delegate bounded analysis to the ${specialist} specialist using the selected skill.`,inputs:['verified intent','minimum relevant live data','authorized memory','selected skill'],output:delegation.expectedOutput,risk:'low',requiresApproval:false,dependsOn:['check-data'],verification:ctx.skill?.verification??'specialist returns evidence for every material claim',specialist}
 ]
 if(mode==='investigate')nodes.push({id:'investigate',objective:'Test explanations against live business signals.',inputs:['specialist findings','facts','metrics','relevant records'],output:'findings and evidence',risk:'low',requiresApproval:false,dependsOn:['delegate'],verification:'each material finding has supporting evidence',specialist})
 if(mode==='execute'||mode==='support'){nodes.push({id:'act',objective:mode==='support'?'Resolve the support objective using permitted Avenize actions.':'Execute the smallest permitted action that achieves the requested outcome.',inputs:['verified specialist findings','user permissions','business policy','skill contract'],output:'operation result',risk,requiresApproval:risk==='high'||risk==='critical'||Boolean(ctx.skill?.approvalRequired),dependsOn:['delegate'],verification:'system confirms the requested state change',specialist,action:true});nodes.push({id:'verify',objective:'Verify the real system state after execution.',inputs:['operation result','system of record'],output:'verification evidence',risk:'low',requiresApproval:false,dependsOn:['act'],verification:'post-action state matches the requested outcome'})}
 return{runId:id(),businessId:ctx.businessId,mode,objective:ctx.question.trim(),specialist,delegation,nodes,approvalRequired:nodes.some(n=>n.requiresApproval),policy:'Avenize-native-first; bounded delegation; skills are contracts; memory is contextual evidence only; Sarah adjudicates; evidence before completion claims',memoryContext:ctx.memoryContext??[],skill:ctx.skill}
}
export function nextRunnableNodes(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.filter(n=>{if(status[n.id]&&status[n.id]!=='pending')return false;return n.dependsOn.every(d=>status[d]==='verified'||status[d]==='partially_verified')})}
export function isPlanComplete(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.every(n=>['verified','partially_verified','not_executed'].includes(status[n.id]))}
export function hasBlockingFailure(plan:SarahPlan,status:Record<string,SarahNodeStatus>){return plan.nodes.some(n=>['blocked','failed'].includes(status[n.id]))}