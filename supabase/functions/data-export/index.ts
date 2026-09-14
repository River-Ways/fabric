import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { getCorsHeaders, isAllowedOrigin } from "../_shared/cors.ts"

const MAX_RECORDS = 5000
const MAX_EXPORTS_PER_WINDOW = 3
const WINDOW_SECONDS = 3600
const ALLOWED_FORMATS = new Set(["csv", "json"])
const TABLES: Record<string, string> = {
  contacts: "contacts",
  tasks: "tasks",
  staff: "staff",
  invoices: "invoices",
  quotes: "quotes",
  projects: "projects",
  payments: "payments",
  inventory: "inventory_items",
  documents: "documents",
}
const SENSITIVE_ENTITIES = new Set(["staff", "payments", "documents", "all"])
const SECRET_KEY = /(password|passwd|secret|token|api[_-]?key|service[_-]?role|private[_-]?key|access[_-]?token|refresh[_-]?token|authorization|cookie|session[_-]?token)/i

const json = (body: unknown, status = 200, req?: Request) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...getCorsHeaders(req), "Content-Type": "application/json", "Cache-Control": "no-store" },
  })

function safeValue(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(safeValue)
  if (!value || typeof value !== "object") return value
  const out: Record<string, unknown> = {}
  for (const [key, value] of Object.entries(value as Record<string, unknown>)) {
    if (SECRET_KEY.test(key)) continue
    out[key] = safeValue(value)
  }
  return out
}

async function rateLimit(userClient: ReturnType<typeof createClient>, userId: string, action: string) {
  const { data, error } = await userClient.rpc("check_auth_rate_limit", {
    p_identifier: userId,
    p_action: action,
    p_max_attempts: MAX_EXPORTS_PER_WINDOW,
    p_window_seconds: WINDOW_SECONDS,
    p_lockout_seconds: WINDOW_SECONDS,
  })
  if (error) throw new Error("Rate-limit check unavailable")
  const row = Array.isArray(data) ? data[0] : data
  if (!row?.allowed) throw new Error("Export rate limit exceeded. Please try again later.")
}

async function getRows(service: ReturnType<typeof createClient>, entityType: string, businessId: string, remaining: number) {
  const table = TABLES[entityType]
  if (!table || remaining <= 0) return []
  const { data, error } = await service.from(table).select("*").eq("business_id", businessId).limit(remaining)
  if (error) throw new Error(`Export query failed for ${entityType}`)
  return (data ?? []).map((row) => ({ __entity: entityType, ...safeValue(row as Record<string, unknown>) as Record<string, unknown> }))
}

async function buildExport(service: ReturnType<typeof createClient>, entityType: string, businessId: string) {
  if (entityType === "all") {
    const output: Record<string, unknown>[] = []
    for (const key of Object.keys(TABLES)) {
      const rows = await getRows(service, key, businessId, MAX_RECORDS - output.length)
      output.push(...rows)
      if (output.length >= MAX_RECORDS) break
    }
    return output.slice(0, MAX_RECORDS)
  }
  return getRows(service, entityType, businessId, MAX_RECORDS)
}

function toCsv(rows: Record<string, unknown>[]) {
  if (!rows.length) return ""
  const headers = Array.from(new Set(rows.flatMap((row) => Object.keys(row))))
  const escape = (value: unknown) => {
    if (value === null || value === undefined) return ""
    const text = typeof value === "string" ? value : JSON.stringify(value)
    return /[",\n\r]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text
  }
  return [headers.join(","), ...rows.map((row) => headers.map((h) => escape(row[h])).join(","))].join("\n")
}

Deno.serve(async (req) => {
  const cors = getCorsHeaders(req)
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors })
  if (!isAllowedOrigin(req)) return json({ error: "Origin not allowed" }, 403, req)
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405, req)

  const authHeader = req.headers.get("Authorization")
  if (!authHeader?.startsWith("Bearer ")) return json({ error: "Unauthorized" }, 401, req)

  const url = Deno.env.get("SUPABASE_URL")
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
  if (!url || !anonKey || !serviceKey) return json({ error: "Export service unavailable" }, 503, req)

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } })
  const service = createClient(url, serviceKey)

  try {
    const { data: authData } = await userClient.auth.getUser()
    const user = authData?.user
    if (!user) return json({ error: "Unauthorized" }, 401, req)

    const { data: staff, error: staffError } = await userClient
      .from("staff")
      .select("id,business_id,role,active")
      .eq("user_id", user.id)
      .limit(1)
      .maybeSingle()
    if (staffError || !staff?.business_id || staff.active === false) return json({ error: "Business membership required" }, 403, req)

    let body: any
    try { body = await req.json() } catch { return json({ error: "Invalid JSON" }, 400, req) }
    const action = body?.action
    const entityType = String(body?.entityType ?? "")
    const format = String(body?.format ?? "")
    const exportId = typeof body?.exportId === "string" ? body.exportId : null

    if (!new Set(["request", "download"]).has(action)) return json({ error: "Unsupported export action" }, 400, req)
    if (action === "request" && (!TABLES[entityType] && entityType !== "all")) return json({ error: "Unsupported export type" }, 400, req)
    if (action === "request" && !ALLOWED_FORMATS.has(format)) return json({ error: "Unsupported export format" }, 400, req)

    const role = String(staff.role ?? "staff")
    const admin = role === "owner" || role === "admin"
    const manager = admin || role === "manager" || role === "team_lead"
    if (!manager) return json({ error: "You do not have permission to export business data" }, 403, req)
    if (action === "request" && SENSITIVE_ENTITIES.has(entityType) && !admin) return json({ error: "This export requires owner/admin permission" }, 403, req)

    await rateLimit(userClient, user.id, `data-export:${action}`)

    if (action === "request") {
      const rows = await buildExport(service, entityType, staff.business_id)
      const filename = `${entityType}_export_${new Date().toISOString().slice(0, 10)}.${format}`
      const { data: created, error } = await service.from("data_exports").insert({
        business_id: staff.business_id,
        user_id: user.id,
        export_type: format,
        entity_type: entityType,
        format,
        status: "completed",
        file_name: filename,
        record_count: rows.length,
        completed_at: new Date().toISOString(),
        expires_at: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString(),
        metadata: { security: "server_generated", max_records: MAX_RECORDS },
      }).select("id,file_name,record_count,created_at,expires_at").single()
      if (error || !created) return json({ error: "Could not create export record" }, 500, req)
      const payload = format === "csv" ? toCsv(rows) : JSON.stringify(rows)
      return json({ export: created, content: payload, mimeType: format === "csv" ? "text/csv" : "application/json" }, 200, req)
    }

    if (!exportId) return json({ error: "Export id required" }, 400, req)
    const { data: exportRecord, error: exportError } = await service.from("data_exports")
      .select("id,business_id,user_id,export_type,entity_type,status,expires_at,download_count")
      .eq("id", exportId)
      .eq("business_id", staff.business_id)
      .maybeSingle()
    if (exportError || !exportRecord) return json({ error: "Export not found" }, 404, req)
    if (exportRecord.user_id !== user.id && !admin) return json({ error: "Export access denied" }, 403, req)
    if (exportRecord.status !== "completed") return json({ error: "Export is not ready" }, 409, req)
    if (exportRecord.expires_at && new Date(exportRecord.expires_at).getTime() < Date.now()) return json({ error: "Export expired" }, 410, req)

    const rows = await buildExport(service, exportRecord.entity_type, staff.business_id)
    const formatOut = ALLOWED_FORMATS.has(exportRecord.export_type) ? exportRecord.export_type : "json"
    const content = formatOut === "csv" ? toCsv(rows) : JSON.stringify(rows)
    await service.from("data_exports").update({ download_count: (exportRecord.download_count ?? 0) + 1, last_downloaded_at: new Date().toISOString() }).eq("id", exportId).eq("business_id", staff.business_id)
    return json({ export: exportRecord, content, mimeType: formatOut === "csv" ? "text/csv" : "application/json" }, 200, req)
  } catch (error) {
    const message = error instanceof Error ? error.message : "Export failed"
    const status = message.toLowerCase().includes("rate limit") ? 429 : 500
    console.error("[data-export]", message)
    return json({ error: message }, status, req)
  }
})
