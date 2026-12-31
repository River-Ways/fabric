import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

async function hashIp(value: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return respond({ ok: false, error: "method_not_allowed" }, 405);

  const rawBody = await req.text();
  if (rawBody.length > 1_000) return respond({ ok: false, error: "request_too_large" }, 413);
  let body: unknown;
  try { body = JSON.parse(rawBody); } catch { body = null; }
  if (!body || typeof body !== "object" || Array.isArray(body) ||
      (body as Record<string, unknown>).event_type !== "signup_failed") {
    return respond({ ok: false, error: "invalid_event" }, 400);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY");
  if (!supabaseUrl || !serviceKey) {
    return respond({ ok: false, error: "server_configuration_unavailable" }, 503);
  }

  const forwardedFor = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  const clientIp = req.headers.get("cf-connecting-ip") ??
    req.headers.get("x-real-ip") ?? forwardedFor;
  if (!clientIp) return respond({ ok: false, error: "rate_limit_unavailable" }, 503);

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const keyHash = await hashIp(clientIp + ":signup-failure", serviceKey);
  const { data: rateRows, error: rateError } = await admin.rpc(
    "consume_platform_event_rate_limit",
    { p_key_hash: keyHash },
  );
  const verdict = Array.isArray(rateRows) ? rateRows[0] : rateRows;
  if (rateError || !verdict || typeof verdict.allowed !== "boolean") {
    console.error("Signup failure alert rate-limit check failed", rateError?.message ?? "invalid verdict");
    return respond({ ok: false, error: "rate_limit_unavailable" }, 503);
  }
  if (!verdict.allowed) {
    return respond({ ok: false, error: "rate_limited", retry_after: Number(verdict.retry_after) || 900 }, 429);
  }

  const { error: logError } = await admin.rpc("log_platform_error", {
    p_source: "auth",
    p_severity: "error",
    p_message: "A signup attempt failed at the authentication service",
    p_source_detail: "signup_failed",
    p_business_id: null,
    p_stack: null,
    p_client_event_id: crypto.randomUUID(),
  });
  if (logError) {
    console.error("Signup failure alert could not be logged", logError.message);
    return respond({ ok: false, error: "alert_log_unavailable" }, 503);
  }

  const { error: evaluateError } = await admin.rpc("evaluate_platform_alerts");
  if (evaluateError) console.error("Signup failure alert evaluation deferred to cron", evaluateError.message);

  return respond({ ok: true }, 202);
});
