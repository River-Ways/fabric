import { supabase } from '../supabase'

export type OperationContext = {
  correlationId: string
  startedAt: number
  businessId?: string | null
  feature?: string | null
}

export function createOperationContext(input: Omit<OperationContext, 'correlationId' | 'startedAt'> = {}): OperationContext {
  return { ...input, correlationId: crypto.randomUUID(), startedAt: performance.now() }
}

export function durationMs(context: OperationContext): number {
  return Math.max(0, Math.round(performance.now() - context.startedAt))
}

export async function recordOperation(
  context: OperationContext,
  eventType: string,
  result: 'started' | 'completed' | 'failed' = 'completed',
  payload: Record<string, unknown> = {},
  severity: 'info' | 'warn' | 'error' | 'critical' = result === 'failed' ? 'error' : 'info',
): Promise<void> {
  const safePayload = { ...payload, duration_ms: durationMs(context) }
  const { error } = await supabase.rpc('emit_platform_activity', {
    p_event_type: eventType,
    p_feature: context.feature ?? null,
    p_business_id: context.businessId ?? null,
    p_result: result,
    p_severity: severity,
    p_service: 'web-app',
    p_correlation_id: context.correlationId,
    p_payload: safePayload,
  })
  if (error) console.warn('Operation telemetry failed:', error)
}

export async function observeOperation<T>(
  context: OperationContext,
  eventType: string,
  action: () => Promise<T>,
  payload: Record<string, unknown> = {},
): Promise<T> {
  await recordOperation(context, eventType, 'started', payload)
  try {
    const result = await action()
    await recordOperation(context, eventType, 'completed', payload)
    return result
  } catch (error) {
    await recordOperation(context, eventType, 'failed', {
      ...payload,
      error_name: error instanceof Error ? error.name : 'UnknownError',
    })
    throw error
  }
}
