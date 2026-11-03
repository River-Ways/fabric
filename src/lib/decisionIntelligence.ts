import { supabase } from "./supabase"

export type DecisionQuestionKey = "lead_intent" | "lead_priority" | "event_priority" | "action_risk"

export type DecisionInferenceResult = {
  decision: string | null
  status: "insufficient_evidence" | "review_required" | "provisional"
  provider: "none" | "laya" | "jev"
  confidence?: number
  probabilityMargin?: number | null
  escalated: boolean
  requiresHumanReview: boolean
  recommendationOnly: true
  executionAllowed?: false
  message?: string
  evidence?: {
    questionKey: DecisionQuestionKey
    contextLength: number
    piiRedactionApplied: boolean
    modelConfidenceIsNotProof: true
  }
}

export type DecisionInferenceInput = {
  businessId: string
  questionKey: DecisionQuestionKey
  /** Minimal, relevant context only. Do not include secrets or unnecessary personal data. */
  state: string
  /** Jev is a third-party API. This must only be true after the user explicitly opts in. */
  externalProcessingConsent?: boolean
}

/**
 * Request a typed, advisory decision from the server-side decision gateway.
 * The function verifies the caller's business membership, applies the shared
 * AI usage cap, redacts common contact details, and records metadata only.
 * It never performs a business action or changes a business record.
 */
export async function inferBusinessDecision(input: DecisionInferenceInput): Promise<DecisionInferenceResult> {
  const { data, error } = await supabase.functions.invoke("decision-intelligence", {
    body: {
      businessId: input.businessId,
      questionKey: input.questionKey,
      state: input.state,
      externalProcessingConsent: input.externalProcessingConsent === true,
    },
  })
  if (error) throw new Error(error.message || "Decision inference is unavailable.")
  if (!data || typeof data !== "object") throw new Error("Decision service returned an invalid response.")
  return data as DecisionInferenceResult
}
