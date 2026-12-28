import type { SarahPlan } from './sarah-orchestrator.ts'
export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assignee_id?: string; due_date?: string; priority?: string }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: string; notes?: string }

export type SarahExecutionActionParse =
  | { ok: true; action: SarahExecutionAction }
  | { ok: false; error: string }

export function parseSarahExecutionAction(value: unknown): SarahExecutionActionParse {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return { ok: false, error: 'Action must be an object.' }
  const input = value as Record<string, unknown>
  const stringField = (key: string, required: boolean, max: number): string | undefined => {
    const raw = input[key]
    if ((raw === undefined || raw === null) && !required) return undefined
    if (typeof raw !== 'string' || raw.length > max) throw new Error(`Invalid action field: ${key}`)
    const normalized = raw.trim()
    if (required && !normalized) throw new Error(`Invalid action field: ${key}`)
    return normalized || undefined
  }
  try {
    if (input.type === 'create_task') {
      if (Object.keys(input).some(key => !['type','title','description','assignee_id','assigned_to','due_date','priority'].includes(key))) throw new Error('Unknown create_task fields.')
      const title = stringField('title', true, 500)!
      const description = stringField('description', false, 5000)
      if (input.assignee_id !== undefined && input.assigned_to !== undefined) throw new Error('Provide assignee_id only once.')
      const assignee_id = stringField(input.assignee_id !== undefined ? 'assignee_id' : 'assigned_to', false, 36)
      if (assignee_id && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(assignee_id)) throw new Error('Invalid assignee.')
      const due_date = stringField('due_date', false, 10)
      if (due_date && (!/^\d{4}-\d{2}-\d{2}$/.test(due_date) || new Date(due_date).toISOString().slice(0,10) !== due_date)) throw new Error('Invalid due date.')
      const priority = stringField('priority', false, 20)
      if (priority && !['low','medium','high','urgent'].includes(priority)) throw new Error('Invalid task priority.')
      return { ok: true, action: { type: 'create_task', title, ...(description ? { description } : {}), ...(assignee_id ? { assignee_id } : {}), ...(due_date ? { due_date } : {}), ...(priority ? { priority } : {}) } }
    }
    if (input.type === 'send_notification') {
      if (Object.keys(input).some(key => !['type','user_id','title','message'].includes(key))) throw new Error('Unknown send_notification fields.')
      const user_id = stringField('user_id', true, 36)!
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(user_id)) throw new Error('Invalid notification recipient.')
      return { ok: true, action: { type: 'send_notification', user_id, title: stringField('title', true, 200)!, message: stringField('message', true, 5000)! } }
    }
    if (input.type === 'update_deal') {
      if (Object.keys(input).some(key => !['type','deal_id','stage','notes'].includes(key))) throw new Error('Unknown update_deal fields.')
      const deal_id = stringField('deal_id', true, 36)!
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(deal_id)) throw new Error('Invalid deal ID.')
      const stage = stringField('stage', false, 100)
      const notes = stringField('notes', false, 5000)
      if (!stage && !notes) throw new Error('A deal stage or notes change is required.')
      return { ok: true, action: { type: 'update_deal', deal_id, ...(stage ? { stage } : {}), ...(notes ? { notes } : {}) } }
    }
    return { ok: false, error: 'Unsupported Sarah action.' }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'Invalid Sarah action.' }
  }
}
export type SarahExecutionResult = { nodeId: string; status: 'verified' | 'blocked' | 'failed' | 'not_executed'; actionType?: SarahExecutionAction['type']; evidence: string[]; error?: string }
const isUuid = (value: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
export async function executeSarahNode(supabase:any,businessId:string,userId:string,plan:SarahPlan,nodeId:string,action:SarahExecutionAction,approvalVerified=false):Promise<SarahExecutionResult>{
 const node=plan.nodes.find(item=>item.id===nodeId);if(!node)return{nodeId,status:'blocked',evidence:[],error:'Unknown plan node.'};if(nodeId!=='act')return{nodeId,status:'blocked',evidence:[],error:'Only the bounded act node can execute a state change.'};if(node.requiresApproval&&!approvalVerified)return{nodeId,status:'blocked',evidence:[],error:'Consequential action requires an authorized approval record.'};
 try{if(action.type==='create_task'){if(!action.title.trim())return{nodeId,status:'failed',evidence:[],error:'Task title is required.'};if(action.assignee_id){const {data:assignee}=await supabase.from('staff').select('id').eq('id',action.assignee_id).eq('business_id',businessId).eq('is_active',true).maybeSingle();if(!assignee)return{nodeId,status:'failed',evidence:[],error:'Assignee is not an active member of this business.'}}const r=await supabase.from('tasks').insert({business_id:businessId,title:action.title.trim().slice(0,500),description:action.description?.trim().slice(0,5000)||null,assignee_id:action.assignee_id||null,due_date:action.due_date||null,priority:action.priority||'medium',status:'todo',created_by:userId}).select('id,title,status').single();if(r.error)throw r.error;return{nodeId,status:'verified',actionType:action.type,evidence:[`task:${r.data.id}`,`task.status=${r.data.status}`]}}
 if(action.type==='send_notification'){if(!isUuid(action.user_id))return{nodeId,status:'failed',evidence:[],error:'Invalid notification recipient.'};const {data:recipient}=await supabase.from('staff').select('id').eq('user_id',action.user_id).eq('business_id',businessId).eq('is_active',true).maybeSingle();if(!recipient)return{nodeId,status:'failed',evidence:[],error:'Notification recipient is not an active member of this business.'};const r=await supabase.from('notifications').insert({user_id:action.user_id,business_id:businessId,title:action.title.trim().slice(0,200),message:action.message.trim().slice(0,5000),type:'sarah',read:false}).select('id,read').single();if(r.error)throw r.error;return{nodeId,status:'verified',actionType:action.type,evidence:[`notification:${r.data.id}`,`notification.read=${r.data.read}`]}}
 if(action.type==='update_deal'){if(!isUuid(action.deal_id))return{nodeId,status:'failed',evidence:[],error:'Invalid deal ID.'};if(!action.stage&&!action.notes)return{nodeId,status:'failed',evidence:[],error:'No deal change supplied.'};const u:any={};if(action.stage)u.stage=action.stage.trim().slice(0,100);if(action.notes)u.notes=action.notes.trim().slice(0,5000);const r=await supabase.from('deals').update(u).eq('id',action.deal_id).eq('business_id',businessId).select('id,stage,notes').single();if(r.error)throw r.error;return{nodeId,status:'verified',actionType:action.type,evidence:[`deal:${r.data.id}`,`deal.stage=${r.data.stage??''}`]}}
 return{nodeId,status:'blocked',evidence:[],error:'Unsupported Sarah action.'}
 }catch(e){return{nodeId,status:'failed',evidence:[],error:e instanceof Error?e.message:'Execution failed.'}}
}
