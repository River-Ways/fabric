import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { getCorsHeaders } from "../_shared/security.ts";

const json = (body: unknown, status: number, headers: Record<string, string>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...headers, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
async function readLimitedBody(req: Request, maxBytes: number): Promise<string | null> {
  if (!req.body) return "";
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(bytes);
}

const ROLES = new Set([
  "platform_owner",
  "platform_admin",
  "security_admin",
  "support_operator",
  "finance_admin",
  "auditor",
]);

Deno.serve(async (req) => {
  const origin = req.headers.get("Origin");
  const cors = { ...getCorsHeaders(origin), "Access-Control-Allow-Methods": "POST, OPTIONS" };
  // Reject browser origins outside the shared allowlist. Requests without an
  // Origin remain valid for trusted server-to-server callers, but still need
  // a verified bearer token and the caller-scoped governance permission.
  if (origin && cors["Access-Control-Allow-Origin"] !== origin) {
    return json({ error: "origin_not_allowed" }, 403, cors);
  }
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405, cors);

  if ((req.headers.get("Content-Type") ?? "").split(";")[0].trim().toLowerCase() !== "application/json") {
    return json({ error: "content_type_must_be_json" }, 415, cors);
  }

  const authorization = req.headers.get("Authorization") ?? "";
  const match = /^Bearer\s+([^\s]+)$/i.exec(authorization);
  if (!match) return json({ error: "unauthorized" }, 401, cors);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) {
    return json({ error: "server_configuration_error" }, 500, cors);
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: { user }, error: authError } = await admin.auth.getUser(match[1]);
  if (authError || !user) return json({ error: "unauthorized" }, 401, cors);

  // Authorization is evaluated with the verified caller's JWT, never the
  // service-role client. The actor ID below comes only from that verified user.
  const caller = createClient(url, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: allowed, error: permissionError } = await caller.rpc(
    "has_riverways_permission",
    { p_permission: "platform.governance" },
  );
  if (permissionError || allowed !== true) {
    return json({ error: "forbidden" }, 403, cors);
  }

  const declaredLength = Number(req.headers.get("Content-Length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > 4096) {
    return json({ error: "payload_too_large" }, 413, cors);
  }
  const raw = await readLimitedBody(req, 4096);
  if (raw === null) return json({ error: "payload_too_large" }, 413, cors);

  let body: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("invalid");
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400, cors);
  }

  const action = body.action;
  const targetUserId = typeof body.userId === "string" ? body.userId.trim() : "";
  const roleKey = typeof body.roleKey === "string" ? body.roleKey.trim() : "";
  const reason = typeof body.reason === "string" ? body.reason.trim() : "";
  if (action !== "grant" && action !== "revoke") {
    return json({ error: "invalid_action" }, 400, cors);
  }
  if (!UUID.test(targetUserId)) return json({ error: "invalid_user_id" }, 400, cors);
  if (!ROLES.has(roleKey)) return json({ error: "invalid_role" }, 400, cors);
  if (reason.length < 8 || reason.length > 1000) {
    return json({ error: "invalid_reason" }, 400, cors);
  }

  const rpc = action === "grant"
    ? "riverways_grant_platform_role"
    : "riverways_revoke_platform_role";
  const { data, error } = await admin.rpc(rpc, {
    p_user_id: targetUserId,
    p_role_key: roleKey,
    p_reason: reason,
    p_actor_user_id: user.id,
  });
  if (error) {
    const denied = error.code === "42501";
    return json(
      { error: denied ? "forbidden" : "role_change_failed" },
      denied ? 403 : 409,
      cors,
    );
  }
  return json({ ok: true, action, roleKey, userId: targetUserId, result: data }, 200, cors);
});
