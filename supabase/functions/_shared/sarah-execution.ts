import type { SarahPlan } from './sarah-orchestrator.ts'
import { authorizeAiTool } from './ai-security.ts'

export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assigned_to?: string; due_date?: string; priority?: string }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: string; notes?: string }

export type SarahExecutionResult = { nodeId: string; status: 'verified' | 'blocked' | 'failed' | 'not_executed'; actionType?: SarahExecutionAction['type']; evidence: string[]; error?: string }

const isUuid = (value: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
const roleCanUseSarah = (role: string, action: SarahExecutionAction['type']) => {
  if (action === 'update_deal') return ['owner', 'admin', 'manager', 'sales_manager', 'sales'].includes(role)
  return ['owner', 'admin', 'manager', 'staff', 'member'].includes(role)
}

export async function executeSarahNode(supabase: any, businessId: string, userId: string, role: string, plan: SarahPlan, nodeId: string, action: SarahExecutionAction, approvalVerified = false): Promise<SarahExecutionResult> {
  const node = plan.nodes.find(item => item.id === nodeId)
  if (!node) return { nodeId, status: 'blocked', evidence: [], error: 'Unknown plan node.' }
  if (nodeId !== 'act') return { nodeId, status: 'blocked', evidence: [], error: 'Only the bounded act node can execute a state change.' }
  if (node.requiresApproval && !approvalVerified) return { nodeId, status: 'blocked', evidence: [], error: 'Consequential action requires an authorized approval record.' }

  try {
    const { data: rateAllowed, error: rateError } = await supabase.rpc('check_auth_rate_limit', {
      p_identifier: userId,
      p_action: 'sarah_execute',
      p_max_attempts: 100,
      p_window_seconds: 300,
      p_lockout_seconds: 300,
    })
    authorizeAiTool({ authenticatedUserId: userId, businessId, rolePermission: roleCanUseSarah(role, action.type), resourceScope: true, rateLimitAllowed: !rateError && rateAllowed !== false })

    if (action.type === 'create_task') {
      if (!action.title.trim()) return { nodeId, status: 'failed', evidence: [], error: 'Task title is required.' }
      if (action.assigned_to) {
        if (!isUuid(action.assigned_to)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid assignee.' }
        const { data: assignee, error: assigneeError } = await supabase.from('staff').select('id').eq('id', action.assigned_to).eq('business_id', businessId).eq('is_active', true).maybeSingle()
        if (assigneeError || !assignee) return { nodeId, status: 'failed', evidence: [], error: 'Assignee is not an active member of this business.' }
      }
      const r = await supabase.from('tasks').insert({ business_id: businessId, title: action.title.trim().slice(0, 500), description: action.description?.trim().slice(0, 5000) || null, assigned_to: action.assigned_to || null, due_date: action.due_date || null, priority: action.priority || 'medium', status: 'todo', created_by: userId }).select('id,title,status').single()
      if (r.error) throw r.error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`task:${r.data.id}`, `task.status=${r.data.status}`] }
    }
    if (action.type === 'send_notification') {
      if (!isUuid(action.user_id)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid notification recipient.' }
      const { data: recipient, error: recipientError } = await supabase.from('staff').select('user_id').eq('user_id', action.user_id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
      if (recipientError || !recipient) return { nodeId, status: 'failed', evidence: [], error: 'Notification recipient is not an active member of this business.' }
      const r = await supabase.from('notifications').insert({ user_id: action.user_id, business_id: businessId, title: action.title.trim().slice(0, 200), message: action.message.trim().slice(0, 5000), type: 'sarah', read: false }).select('id,read').single()
      if (r.error) throw r.error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`notification:${r.data.id}`, `notification.read=${r.data.read}`] }
    }
    if (action.type === 'update_deal') {
      if (!isUuid(action.deal_id)) return { nodeId, status: 'failed', evidence: [], error: 'Invalid deal ID.' }
      if (!action.stage && !action.notes) return { nodeId, status: 'failed', evidence: [], error: 'No deal change supplied.' }
      const u: Record<string, string> = {}
      if (action.stage) u.stage = action.stage.trim().slice(0, 100)
      if (action.notes) u.notes = action.notes.trim().slice(0, 5000)
      const r = await supabase.from('deals').update(u).eq('id', action.deal_id).eq('business_id', businessId).select('id,stage,notes').single()
      if (r.error) throw r.error
      return { nodeId, status: 'verified', actionType: action.type, evidence: [`deal:${r.data.id}`, `deal.stage=${r.data.stage ?? ''}`] }
    }
    return { nodeId, status: 'blocked', evidence: [], error: 'Unsupported Sarah action.' }
  } catch (e) { return { nodeId, status: 'failed', evidence: [], error: e instanceof Error ? e.message : 'Execution failed.' } }
}
