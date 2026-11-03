// Avenize Decision Intelligence — typed, recommendation-only inference gateway.
// No business writes are performed here. Model output is advisory and must never
// bypass Avenize's existing permissions, RPCs, or human-approval workflow.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const DAILY_CAP = 100
const JEV_ENDPOINT = "https://api.typesafe.ai/v1/systemone"
const LAYA_TIMEOUT_MS = 4_000
const JEV_TIMEOUT_MS = 8_000

type QuestionKey = "lead_intent" | "lead_priority" | "event_priority" | "action_risk"
type Criteria = Record<string, string>
type Spec = { instructions: string; criteria: Criteria; riskSensitive: boolean }

const SPECS: Record<QuestionKey, Spec> = {
  lead_intent: {
    instructions: "Classify the primary business intent. If multiple intents are materially present or the message is ambiguous, choose mixed_or_unclear.",
    criteria: {
      sales: "Purchase interest, pricing, demo, proposal, or expansion.",
      support: "Product issue, complaint, troubleshooting, or help request.",
      billing: "Invoice, payment, refund, subscription charge, or account balance.",
      mixed_or_unclear: "Multiple materially different intents, insufficient context, or unclear intent.",
      other: "A clear business request that does not fit the other categories.",
    },
    riskSensitive: false,
  },
  lead_priority: {
    instructions: "Rank follow-up urgency from the supplied evidence only. Do not infer deal value, authority, or deadlines that are not stated.",
    criteria: {
      immediate: "Explicit near-term deadline, active service interruption, or time-critical buying decision.",
      high: "Clear buying intent or material unresolved issue without an immediate deadline.",
      normal: "A valid request that can follow the normal response queue.",
      low: "No actionable request, vague interest, or informational message.",
      insufficient_evidence: "The supplied information is not enough to rank urgency.",
    },
    riskSensitive: false,
  },
  event_priority: {
    instructions: "Classify the operational urgency of this business event from the supplied facts only.",
    criteria: {
      critical: "Immediate threat to safety, security, legal compliance, or material business continuity.",
      high: "Significant customer, financial, or operational impact requiring prompt human attention.",
      normal: "Actionable event suitable for the normal workflow.",
      low: "Informational event with no immediate action required.",
      insufficient_evidence: "Insufficient facts to determine operational priority.",
    },
    riskSensitive: true,
  },
  action_risk: {
    instructions: "Assess the risk of the proposed action. Treat irreversible, financial, privacy, access-control, and external communication actions conservatively.",
    criteria: {
      critical: "Potentially irreversible, privileged, cross-tenant, high-impact financial, security, or sensitive personal-data action.",
      high: "Material business impact or external communication requiring explicit review.",
      medium: "Reversible business change with limited impact.",
      low: "Read-only or easily reversible, low-impact action.",
      insufficient_evidence: "The action or its consequences are not sufficiently specified.",
    },
    riskSensitive: true,
  },
}

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...HEADERS, "Content-Type": "application/json" } })

function isQuestionKey(value: unknown): value is QuestionKey {
  return typeof value === "string" && Object.prototype.hasOwnProperty.call(SPECS, value)
}

function parseAnswer(payload: any, provider: "laya" | "jev", spec: Spec) {
  const answer = payload?.answers?.decision
  const choice = answer?.choice
  const confidence = Number(answer?.confidence)
  const probabilities = answer?.probabilities && typeof answer.probabilities === "object"
    ? answer.probabilities as Record<string, number>
    : {}
  if (typeof choice !== "string" || !Object.prototype.hasOwnProperty.call(spec.criteria, choice)) {
    throw new Error("Provider returned a choice outside the server-defined decision schema.")
  }
  if (!Number.isFinite(confidence) || confidence < 0 || confidence > 1) {
    throw new Error("Provider returned an invalid confidence value.")
  }
  const ranked = Object.entries(probabilities)
    .filter(([key, value]) => Object.prototype.hasOwnProperty.call(spec.criteria, key) && Number.isFinite(Number(value)))
    .sort((a, b) => Number(b[1]) - Number(a[1]))
  const margin = ranked.length > 1 ? Number(ranked[0][1]) - Number(ranked[1][1]) : null
  return { choice, confidence, margin, provider }
}

async function postJson(url: string, body: unknown, token: string, timeoutMs: number) {
  const response = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(timeoutMs),
  })
  if (!response.ok) throw new Error(`Inference provider returned HTTP ${response.status}.`)
  return response.json()
}

function redactCommonPii(value: string) {
  return value
    .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[redacted-email]")
    .replace(/(?:\+?\d[\d\s().-]{7,}\d)/g, "[redacted-phone]")
}

function isMultiIntent(text: string) {
  const s = text.toLowerCase()
  const groups = [
    /\b(refund|invoice|payment|charged|billing|subscription)\b/,
    /\b(buy|purchase|pricing|quote|demo|proposal|upgrade)\b/,
    /\b(error|bug|broken|crash|cannot log|can't log|support|complaint)\b/,
    /\b(delivery|shipping|shipment|dispatch|tracking|not received)\b/,
  ]
  return groups.filter((pattern) => pattern.test(s)).length > 1
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: HEADERS })
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405)

  const supabaseUrl = Deno.env.get("SUPABASE_URL")
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
  if (!supabaseUrl || !anonKey || !serviceKey) return reply({ error: "Decision service is not configured." }, 503)

  const jwt = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "")
  if (!jwt) return reply({ error: "Unauthorized" }, 401)

  try {
    let body: any
    try { body = await req.json() } catch { return reply({ error: "Invalid JSON" }, 400) }
    if (!isQuestionKey(body?.questionKey)) return reply({ error: "Unsupported decision type." }, 400)
    const questionKey: QuestionKey = body.questionKey
    const spec = SPECS[questionKey]
    const businessId = typeof body.businessId === "string" ? body.businessId : ""
    const rawState = typeof body.state === "string" ? body.state.trim() : ""
    if (!businessId || !rawState) return reply({ error: "Business and decision context are required." }, 400)
    if (rawState.length > 4_000) return reply({ error: "Decision context exceeds the 4,000-character limit." }, 413)

    const userClient = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
    const service = createClient(supabaseUrl, serviceKey)
    const { data: authData, error: authError } = await userClient.auth.getUser()
    const user = authData?.user
    if (authError || !user) return reply({ error: "Unauthorized" }, 401)

    // Bind every request to a business membership proven by the caller's JWT.
    const { data: staff, error: staffError } = await userClient
      .from("staff").select("id,business_id").eq("user_id", user.id).eq("business_id", businessId).maybeSingle()
    if (staffError || !staff?.id) return reply({ error: "Business membership could not be verified." }, 403)

    // Use the existing platform activity stream for metadata-only usage
    // accounting. No prompt, answer, contact name, or customer content is stored.
    const dayStart = new Date()
    dayStart.setHours(0, 0, 0, 0)
    const { count, error: capError } = await service.from("platform_activity_events")
      .select("id", { count: "exact", head: true })
      .eq("business_id", businessId).eq("feature", "decision-intelligence")
      .eq("event_type", "ai.requested").gte("created_at", dayStart.toISOString())
    if (capError) return reply({ error: "Usage limit could not be verified. Try again later." }, 503)
    if ((count ?? 0) >= DAILY_CAP) return reply({ error: `Daily AI limit reached (${DAILY_CAP} requests per business).` }, 429)
    const { error: auditStartError } = await userClient.rpc("emit_platform_activity", {
      p_event_type: "ai.requested", p_feature: "decision-intelligence", p_business_id: businessId,
      p_result: "started", p_severity: "info", p_service: "edge-fn", p_correlation_id: null,
      p_payload: { question_key: questionKey },
    })
    if (auditStartError) return reply({ error: "Usage event could not be recorded. No inference was attempted." }, 503)

    const startedAt = Date.now()
    const state = redactCommonPii(rawState)
    const question = {
      state,
      model: Deno.env.get("TYPESAFE_MODEL") || "jev-latest",
      questions: {
        decision: { type: "choice", instructions: spec.instructions, criteria: spec.criteria },
      },
    }

    const layaUrl = Deno.env.get("LAYA_DECISION_URL")
    const layaToken = Deno.env.get("LAYA_DECISION_TOKEN")
    const jevKey = Deno.env.get("TYPESAFE_API_KEY")
    const externalConsent = body.externalProcessingConsent === true
    let candidate: ReturnType<typeof parseAnswer> | null = null
    let providerError: string | null = null
    let escalated = false

    // Laya is an optional self-hosted HTTP adapter. The adapter must return
    // the same typed-answer envelope as the upstream Laya Router. We do not
    // attempt to run MLX/ONNX weights inside a Cloudflare Worker.
    if (layaUrl && layaToken) {
      try {
        const payload = await postJson(layaUrl, question, layaToken, LAYA_TIMEOUT_MS)
        candidate = parseAnswer(payload, "laya", spec)
      } catch (error) {
        providerError = error instanceof Error ? error.message : "Laya inference failed."
      }
    }

    const ambiguous = questionKey === "lead_intent" && isMultiIntent(state)
    const weakLocalSignal = !candidate || candidate.confidence < 0.8 || (candidate.margin != null && candidate.margin < 0.25)
    const mustEscalate = spec.riskSensitive || ambiguous || weakLocalSignal

    // Jev is a third-party hosted API. It is only called when the caller
    // explicitly opts into external processing for this request.
    if (mustEscalate && jevKey && externalConsent) {
      try {
        const payload = await postJson(JEV_ENDPOINT, question, jevKey, JEV_TIMEOUT_MS)
        candidate = parseAnswer(payload, "jev", spec)
        escalated = true
        providerError = null
      } catch (error) {
        providerError = error instanceof Error ? error.message : "Jev inference failed."
      }
    }

    const auditResult = async (result: string, provider: string) => {
      await userClient.rpc("emit_platform_activity", {
        p_event_type: result === "failed" ? "ai.failed" : "ai.completed",
        p_feature: "decision-intelligence", p_business_id: businessId,
        p_result: result, p_severity: result === "failed" ? "warn" : "info",
        p_service: "edge-fn", p_correlation_id: null,
        p_payload: { question_key: questionKey, provider, escalated, duration_ms: Date.now() - startedAt },
      })
    }

    if (!candidate) {
      await auditResult("failed", "none")
      return reply({
        decision: null,
        status: "insufficient_evidence",
        provider: "none",
        escalated,
        requiresHumanReview: true,
        recommendationOnly: true,
        executionAllowed: false,
        message: providerError || (mustEscalate && jevKey && !externalConsent
          ? "This decision needs a second opinion, but external processing was not authorised."
          : "No decision model is configured or available. No recommendation was generated."),
      })
    }

    const needsReview = spec.riskSensitive || ambiguous || candidate.choice === "insufficient_evidence" ||
      candidate.choice === "mixed_or_unclear" || candidate.confidence < 0.85 || (candidate.margin != null && candidate.margin < 0.25)
    await auditResult("completed", candidate.provider)

    return reply({
      decision: candidate.choice,
      confidence: candidate.confidence,
      probabilityMargin: candidate.margin,
      provider: candidate.provider,
      escalated,
      status: needsReview ? "review_required" : "provisional",
      requiresHumanReview: needsReview,
      recommendationOnly: true,
      executionAllowed: false,
      evidence: {
        questionKey,
        contextLength: rawState.length,
        piiRedactionApplied: state !== rawState,
        modelConfidenceIsNotProof: true,
      },
    })
  } catch (error) {
    // Never log request state, prompts, provider payloads, or credentials.
    console.error("[decision-intelligence] request failed", error instanceof Error ? error.message : "unknown")
    return reply({ error: "Decision inference failed. No business action was taken." }, 500)
  }
})
