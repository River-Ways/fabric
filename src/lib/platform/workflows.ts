import { supabase } from '../supabase'
import { createIdempotencyKey } from './idempotency'

export type WorkflowRequest = {
  businessId: string
  workflowKey: string
  referenceType?: string | null
  referenceId?: string | null
  input?: Record<string, unknown>
  idempotencyKey?: string
}

export type WorkflowHandle = { id: string; idempotencyKey: string }

/**
 * Durable workflow entry point. The database is the source of truth and owns
 * uniqueness/retry semantics; callers never create a second workflow engine.
 */
export async function enqueueWorkflow(request: WorkflowRequest): Promise<WorkflowHandle> {
  const idempotencyKey = request.idempotencyKey ?? createIdempotencyKey(request.workflowKey)
  const { data, error } = await supabase.rpc('enqueue_avenize_workflow', {
    p_business_id: request.businessId,
    p_workflow_key: request.workflowKey,
    p_reference_type: request.referenceType ?? null,
    p_reference_id: request.referenceId ?? null,
    p_input: request.input ?? {},
    p_idempotency_key: idempotencyKey,
  })
  if (error) throw error
  if (typeof data !== 'string') throw new Error('Workflow enqueue returned no execution id')
  return { id: data, idempotencyKey }
}

export async function getWorkflowExecution(executionId: string) {
  const { data, error } = await supabase
    .from('avenize_workflow_executions')
    .select('id,business_id,workflow_key,reference_type,reference_id,status,current_step,input,output,error,started_at,completed_at,created_at,updated_at')
    .eq('id', executionId)
    .maybeSingle()
  if (error) throw error
  return data
}

export async function getWorkflowSteps(executionId: string) {
  const { data, error } = await supabase
    .from('avenize_workflow_steps')
    .select('id,step_key,step_order,status,input,output,error,started_at,completed_at,created_at')
    .eq('workflow_execution_id', executionId)
    .order('step_order')
  if (error) throw error
  return data ?? []
}
