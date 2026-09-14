import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const WINDOW_MINUTES = 15
const USER_ACTION_THRESHOLD = 100
const SENSITIVE_ACTION_THRESHOLD = 20
const SENSITIVE_ACTIONS = new Set(["login", "export", "import", "delete", "payment", "permission", "role_change", "security"])

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } })
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405)
  const expected = Deno.env.get("SECURITY_ANOMALY_CRON_SECRET")
  const supplied = req.headers.get("x-anomaly-cron-secret")
  if (!expected || !supplied || supplied !== expected) return json({ error: "Unauthorized" }, 401)

  const url = Deno.env.get("SUPABASE_URL")
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
  if (!url || !serviceKey) return json({ error: "Scanner unavailable" }, 503)
  const service = createClient(url, serviceKey)
  const since = new Date(Date.now() - WINDOW_MINUTES * 60 * 1000).toISOString()

  try {
    const { data: logs, error } = await service.from("audit_logs")
      .select("id,business_id,user_id,action,entity_type,created_at")
      .gte("created_at", since)
      .not("user_id", "is", null)
      .limit(10000)
    if (error) throw error

    const groups = new Map<string, { businessId: string; userId: string; total: number; sensitive: number; actions: string[] }>()
    for (const row of logs ?? []) {
      const key = `${row.business_id}:${row.user_id}`
      const current = groups.get(key) ?? { businessId: row.business_id, userId: row.user_id, total: 0, sensitive: 0, actions: [] }
      current.total += 1
      if (SENSITIVE_ACTIONS.has(String(row.action).toLowerCase())) current.sensitive += 1
      if (current.actions.length < 8) current.actions.push(String(row.action))
      groups.set(key, current)
    }

    const anomalies = [...groups.values()].filter((g) => g.total >= USER_ACTION_THRESHOLD || g.sensitive >= SENSITIVE_ACTION_THRESHOLD)
    let emitted = 0
    for (const anomaly of anomalies) {
      const reason = anomaly.total >= USER_ACTION_THRESHOLD ? "user_action_velocity" : "sensitive_action_velocity"
      const { count } = await service.from("audit_logs")
        .select("id", { count: "exact", head: true })
        .eq("business_id", anomaly.businessId)
        .eq("user_id", anomaly.userId)
        .eq("action", "security_anomaly_detected")
        .gte("created_at", new Date(Date.now() - 60 * 60 * 1000).toISOString())
      if ((count ?? 0) > 0) continue

      const { error: auditError } = await service.rpc("record_audit", {
        p_business_id: anomaly.businessId,
        p_user_id: anomaly.userId,
        p_action: "security_anomaly_detected",
        p_entity_type: "security",
        p_entity_id: null,
        p_old_values: null,
        p_new_values: {
          reason,
          window_minutes: WINDOW_MINUTES,
          total_actions: anomaly.total,
          sensitive_actions: anomaly.sensitive,
          observed_actions: anomaly.actions,
          automated: true,
        },
      })
      if (!auditError) emitted += 1
    }

    return json({ scanned: logs?.length ?? 0, anomaly_candidates: anomalies.length, alerts_emitted: emitted, window_minutes: WINDOW_MINUTES })
  } catch (error) {
    console.error("[security-anomaly-scan]", error)
    return json({ error: "Anomaly scan failed" }, 500)
  }
})
