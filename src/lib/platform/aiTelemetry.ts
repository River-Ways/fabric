import { createOperationContext, recordOperation } from './observability'

export type AITelemetryInput = {
  businessId: string
  feature: string
  mode: 'answer' | 'investigate' | 'execute' | 'support'
  model?: string | null
  inputTokens?: number | null
  outputTokens?: number | null
}

export async function recordAIStarted(input: AITelemetryInput) {
  const context = createOperationContext({ businessId: input.businessId, feature: input.feature })
  await recordOperation(context, 'ai.requested', 'started', {
    mode: input.mode,
    model: input.model ?? undefined,
  })
  return context
}

export async function recordAICompleted(
  context: ReturnType<typeof createOperationContext>,
  input: Pick<AITelemetryInput, 'mode' | 'model' | 'inputTokens' | 'outputTokens'>,
) {
  await recordOperation(context, 'ai.completed', 'completed', {
    mode: input.mode,
    model: input.model ?? undefined,
    input_tokens: input.inputTokens ?? undefined,
    output_tokens: input.outputTokens ?? undefined,
  })
}

export async function recordAIFailed(
  context: ReturnType<typeof createOperationContext>,
  input: Pick<AITelemetryInput, 'mode' | 'model'>,
  errorName?: string,
) {
  await recordOperation(context, 'ai.failed', 'failed', {
    mode: input.mode,
    model: input.model ?? undefined,
    error_name: errorName ?? 'AIExecutionError',
  }, 'error')
}
