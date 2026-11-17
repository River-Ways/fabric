import { supabase } from './supabase'
import { inferSarahActionIntent, type SarahActionIntent } from './sarahActionIntent'

export type SarahPlanNode = { id:string; objective:string; inputs:string[]; output:string; risk:'low'|'medium'|'high'|'critical'; requiresApproval:boolean; dependsOn:string[]; verification:string }
export type SarahPlan = { runId:string; mode:'answer'|'investigate'|'execute'|'support'; objective:string; nodes:SarahPlanNode[]; approvalRequired:boolean; policy:string }
export type SarahExecutionAction = { type:'create_task'; title:string; description?:string; assigned_to?:string; due_date?:string; priority?:string } | { type:'send_notification'; user_id:string; title:string; message:string } | { type:'update_deal'; deal_id:string; stage?:string; notes?:string }
export type SarahApprovalResult = { runId:string; status:string; approverId?:string; intent?:SarahActionIntent; expiresAt?:string }

export async function createSarahPlan(question:string,permissions:string[]=[],businessId?:string):Promise<SarahPlan>{const{data,error}=await supabase.functions.invoke('sarah-plan',{body:{question,permissions,business_id:businessId}});if(error)throw error;if(data?.error)throw new Error(String(data.error));if(!data?.plan)throw new Error('Sarah returned no plan.');return data.plan as SarahPlan}

export function getSarahActionIntent(question:string,action:SarahExecutionAction):SarahActionIntent{return inferSarahActionIntent(question,action.type)}

export async function requestSarahApproval(question:string,nodeId:string,action:SarahExecutionAction,intent:SarahActionIntent,businessId?:string):Promise<SarahApprovalResult>{const{data,error}=await supabase.functions.invoke('sarah-approval',{body:{operation:'request',question,node_id:nodeId,action,intent,business_id:businessId}});if(error)throw error;if(data?.error)throw new Error(String(data.error));return data as SarahApprovalResult}
export async function approveSarahAction(runId:string,businessId?:string):Promise<SarahApprovalResult>{const{data,error}=await supabase.functions.invoke('sarah-approval',{body:{operation:'approve',run_id:runId,business_id:businessId}});if(error)throw error;if(data?.error)throw new Error(String(data.error));return data as SarahApprovalResult}
export async function rejectSarahAction(runId:string,reason?:string,businessId?:string):Promise<SarahApprovalResult>{const{data,error}=await supabase.functions.invoke('sarah-approval',{body:{operation:'reject',run_id:runId,reason,business_id:businessId}});if(error)throw error;if(data?.error)throw new Error(String(data.error));return data as SarahApprovalResult}

export async function executeSarahPlanNode(question:string,nodeId:string,action:SarahExecutionAction,runId?:string,businessId?:string){const{data,error}=await supabase.functions.invoke('sarah-execute',{body:{question,node_id:nodeId,action,run_id:runId,business_id:businessId}});if(error)throw error;if(data?.error)throw new Error(String(data.error));if(!data?.result)throw new Error('Sarah returned no execution result.');return data.result as {nodeId:string;status:string;actionType?:string;evidence:string[];error?:string;runId?:string}}
