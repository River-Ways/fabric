import type { SarahPlan } from './sarah-orchestrator.ts'

export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assigned_to?: string; due_date?: string; priority?: string }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: string; notes?: string }

export type SarahExecutionResult = {
  nodeId: string
  status: 'verified' | 'blocked' | 'failed' | 'not_executed'
  actionType?: SarahExecutionAction['type']
  evidence: string[]
  error?: string
}

const isUuid = (value: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)

export async function executeSarahNode(
  supabase: any,
  businessId: string,
  userId: string,
  plan: SarahPlan,
  nodeId: string,
  action: SarahExecutionAction,
  approved = false,
): Promise<SarahExecutionResult> {
  const node = plan.nodes.find((item) => item.id === nodeId)
  if (!node) return { nodeId, status: 'blocked', evidence: [], error: 'Unknown plan node.' }
  if (node.id !== 'act') return { nodeId, status: 'blocked', evidence: [], error: 'Only the bounded act node can execute a state change.' }
  // High/critical actions remain blocked in this first execution adapter. A
  // future approval service must establish who approved what before they run.
  if (node.requiresApproval) return { nodeId, status: 'blocked', evidence: [], error: 'Consequential action requires an authorized approval record.' }
  if (!action || typeof action !== 'object') return { nodeId, status: 'not_executed', evidence: [], error: 'No executable action was supplied.' }

  try {
    if (action.type === 'create_task') {
      if (!action.title.trim()) return { nodeId, status: 'failed', evidence: [], error: 'Task title is required.' }
      if (action.assigned_to && !isUuid(action.assigned_to)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid assignee.' }
      const { data, error } = await supabase.from('tasks').insert({
        business_id: businessId, title: action.title.trim().slice(0, 500),
        description: action.description?.trim().slice(0, 5000) || null,
        assigned_to: action.assigned_to || null, due_date: action.due_date || null,
        priority: action.priority || 'medium', status: 'todo', created_by: userId,
      }).select('id,title,status').single()
      if (error) throw error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`task:${data.id}`, `task.status=${data.status}`] }
    }

    if (action.type === 'send_notification') {
      if (!isUuid(action.user_id)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid notification recipient.' }
      const { data, error } = await supabase.from('notifications').insert({
        user_id: action.user_id, business_id: businessId, title: action.title.trim().slice(0, 200),
        message: action.message.trim().slice(0, 5000), type: 'sarah', read: false,
      }).select('id,read').single()
      if (error) throw error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`notification:${data.id}`, `notification.read=${data.read}`] }
    }

    if (action.type === 'update_deal') {
      if (!isUuid(action.deal_id)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid deal ID.' }
      if (!action.stage && !action.notes) return { nodeId, status: 'failed', evidence: [], error: 'No deal change supplied.' }
      const updates: Record<string, string> = {}
      if (action.stage) updates.stage = action.stage.trim().slice(0, 100)
      if (action.notes) updates.notes = action.notes.trim().slice(0, 5000)
      const { data, error } = await supabase.from('deals').update(updates).eq('id', action.deal_id).eq('business_id', businessId).select('id,stage,notes').single()
      if (error) throw error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`deal:${data.id}`, `deal.stage=${data.stage ?? ''}`] }
    }

    return { nodeId, status: 'blocked', evidence: [], error: 'Unsupported Sarah action.' }
  } catch (error) {
    return { nodeId, status: 'failed', evidence: [], error: error instanceof Error ? error.message : 'Execution failed.' }
  }
}
