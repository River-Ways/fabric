import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import type { SarahPlan, SarahPlanNode } from './sarah-orchestrator.ts'

export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assigned_to?: string; due_date?: string; priority?: 'low' | 'medium' | 'high' | 'urgent' }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: 'prospect' | 'qualified' | 'proposal' | 'negotiation' | 'won' | 'lost' | 'hot' | 'active'; notes?: string }

export type SarahExecutionResult = {
  status: 'completed' | 'failed' | 'blocked'
  action: string
  recordId?: string
  summary: string
  error?: string
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const DEAL_STAGES = new Set(['prospect', 'qualified', 'proposal', 'negotiation', 'won', 'lost', 'hot', 'active'])
const TASK_PRIORITIES = new Set(['low', 'medium', 'high', 'urgent'])

export function validateSarahActionPayload(action: SarahExecutionAction): string | null {
  if (action.type === 'create_task') {
    if (typeof action.title !== 'string' || !action.title.trim() || action.title.trim().length > 500) return 'Task title must be between 1 and 500 characters.'
    if (action.description !== undefined && (typeof action.description !== 'string' || action.description.length > 5000)) return 'Task description must be 5,000 characters or fewer.'
    if (action.assigned_to !== undefined && !UUID_RE.test(action.assigned_to)) return 'Task assignee must be a valid staff identifier.'
    if (action.due_date !== undefined) {
      const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(action.due_date)
      const date = match ? new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]))) : null
      if (!date || date.toISOString().slice(0, 10) !== action.due_date) return 'Task due date must be a valid YYYY-MM-DD date.'
    }
    if (action.priority !== undefined && !TASK_PRIORITIES.has(action.priority)) return 'Task priority is invalid.'
    return null
  }
  if (action.type === 'send_notification') {
    if (!UUID_RE.test(action.user_id)) return 'Notification recipient must be a valid user identifier.'
    if (typeof action.title !== 'string' || !action.title.trim() || action.title.trim().length > 200) return 'Notification title must be between 1 and 200 characters.'
    if (typeof action.message !== 'string' || !action.message.trim() || action.message.trim().length > 5000) return 'Notification message must be between 1 and 5,000 characters.'
    return null
  }
  if (action.type === 'update_deal') {
    if (!UUID_RE.test(action.deal_id)) return 'Deal identifier is invalid.'
    if (action.stage !== undefined && !DEAL_STAGES.has(action.stage)) return 'Deal stage is invalid.'
    if (action.notes !== undefined && (typeof action.notes !== 'string' || action.notes.length > 5000)) return 'Deal notes must be 5,000 characters or fewer.'
    if (action.stage === undefined && action.notes === undefined) return 'A deal stage or note change is required.'
    return null
  }
  return 'Action type is not supported.'
}

export async function executeSarahNode(
  supabase: SupabaseClient,
  businessId: string,
  userId: string,
  plan: SarahPlan,
  nodeId: string,
  action: SarahExecutionAction,
  approvalVerified = false,
  allowedTools: string[] = [],
): Promise<SarahExecutionResult> {
  const node: SarahPlanNode | undefined = plan.nodes.find(n => n.id === nodeId)
  if (!node) return { status: 'failed', action: action.type, summary: 'Plan node not found.', error: 'invalid_node' }
  if (!node.action) return { status: 'failed', action: action.type, summary: 'This plan node is not executable.', error: 'not_executable' }
  if (!allowedTools.includes(action.type)) {
    return { status: 'blocked', action: action.type, summary: 'This skill is not authorized to use the requested tool.', error: 'tool_not_allowed' }
  }
  if (node.requiresApproval && !approvalVerified) {
    return { status: 'blocked', action: action.type, summary: 'This action requires human approval before execution.', error: 'approval_required' }
  }

  const validationError = validateSarahActionPayload(action)
  if (validationError) return { status: 'failed', action: action.type, summary: validationError, error: 'invalid_action_payload' }

  try {
    if (action.type === 'create_task') {
      if (action.assigned_to) {
        const { data: assignee, error: assigneeError } = await supabase
          .from('staff').select('id')
          .eq('id', action.assigned_to).eq('business_id', businessId).eq('is_active', true).maybeSingle()
        if (assigneeError) throw assigneeError
        if (!assignee) return { status: 'failed', action: action.type, summary: 'The assignee must be an active member of this business.', error: 'assignee_outside_business' }
      }

      const { data, error } = await supabase.from('tasks').insert({
        business_id: businessId,
        title: action.title.trim(),
        description: action.description?.trim() || null,
        assigned_to: action.assigned_to || null,
        due_date: action.due_date || null,
        priority: action.priority || 'medium',
        status: 'todo',
        created_by: userId,
      }).select('id').single()
      if (error) throw error
      return { status: 'completed', action: action.type, recordId: data.id, summary: 'Task created successfully.' }
    }

    if (action.type === 'send_notification') {
      const { data: recipient, error: recipientError } = await supabase
        .from('staff').select('id')
        .eq('user_id', action.user_id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
      if (recipientError) throw recipientError
      if (!recipient) return { status: 'failed', action: action.type, summary: 'Notifications can only be sent to an active member of this business.', error: 'recipient_outside_business' }

      const { data, error } = await supabase.from('notifications').insert({
        business_id: businessId,
        user_id: action.user_id,
        title: action.title.trim(),
        message: action.message.trim(),
        type: 'sarah',
      }).select('id').single()
      if (error) throw error
      return { status: 'completed', action: action.type, recordId: data.id, summary: 'Notification sent successfully.' }
    }

    if (action.type === 'update_deal') {
      const updates: Record<string, unknown> = {}
      if (action.stage !== undefined) updates.stage = action.stage
      if (action.notes !== undefined) updates.notes = action.notes.trim()
      const { data, error } = await supabase.from('deals').update(updates)
        .eq('id', action.deal_id).eq('business_id', businessId)
        .select('id,stage').single()
      if (error) throw error
      return { status: 'completed', action: action.type, recordId: data.id, summary: 'Deal updated successfully.' }
    }

    return { status: 'failed', action: 'unsupported', summary: 'Action type is not supported.', error: 'unsupported_action' }
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Unknown execution error'
    return { status: 'failed', action: action.type, summary: 'Action execution failed.', error: message }
  }
}
