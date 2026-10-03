export type JevChoiceDecision = {
  enabled: boolean
  model?: string
  choice?: string
  confidence?: number
  probabilities?: Record<string, number>
  usage?: { input_tokens?: number; output_tokens?: number }
  error?: string
}

type JevQuestion = {
  type: 'choice'
  instructions: string
  criteria: Record<string, string>
}

type JevResponse = {
  model?: string
  answers?: Record<string, {
    type?: string
    choice?: string
    confidence?: number
    probabilities?: Record<string, number>
  }>
  usage?: { input_tokens?: number; output_tokens?: number }
}

const API_URL = 'https://api.typesafe.ai/v1/systemone'

export async function evaluateJevChoice(
  state: unknown,
  instructions: string,
  criteria: Record<string, string>,
): Promise<JevChoiceDecision> {
  const apiKey = Deno.env.get('TYPESAFE_API_KEY')
  const enabled = Deno.env.get('JEV_ENABLED') === 'true'
  if (!enabled || !apiKey) return { enabled: false }

  const model = Deno.env.get('JEV_MODEL') || 'jev-latest'
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), 1500)

  try {
    const question: JevQuestion = {
      type: 'choice',
      instructions,
      criteria,
    }
    const response = await fetch(API_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ state, model, questions: { decision: question } }),
      signal: controller.signal,
    })
    if (!response.ok) {
      return { enabled: true, model, error: `Jev returned HTTP ${response.status}.` }
    }

    const payload = await response.json() as JevResponse
    const answer = payload.answers?.decision
    if (!answer || answer.type !== 'choice' || !answer.choice) {
      return { enabled: true, model, error: 'Jev returned an invalid choice answer.' }
    }

    return {
      enabled: true,
      model: payload.model || model,
      choice: answer.choice,
      confidence: typeof answer.confidence === 'number' ? answer.confidence : undefined,
      probabilities: answer.probabilities,
      usage: payload.usage,
    }
  } catch (error) {
    return {
      enabled: true,
      model,
      error: error instanceof Error ? error.message : 'Jev request failed.',
    }
  } finally {
    clearTimeout(timer)
  }
}
