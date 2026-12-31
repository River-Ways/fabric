import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const allowedSources = new Set([
  "website", "referral", "social", "ad", "email", "phone", "event", "other", "contact",
]);
const allowedInterests = new Set(["crm", "finance", "projects", "hr", "full"]);
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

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

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY");
  if (!supabaseUrl || !serviceKey) {
    return respond({ ok: false, error: "server_configuration_unavailable" }, 503);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const reportFailure = async (businessId: string | null = null) => {
    try {
      const { error: logError } = await admin.rpc("log_platform_error", {
        p_source: "edge-function",
        p_severity: "error",
        p_message: "A lead submission could not be saved",
        p_source_detail: "lead_capture_failed",
        p_business_id: businessId,
        p_stack: null,
        p_client_event_id: crypto.randomUUID(),
      });
      if (logError) console.error("Lead failure alert could not be logged", logError.message);
      const { error: evaluateError } = await admin.rpc("evaluate_platform_alerts");
      if (evaluateError) console.error("Lead failure alert evaluation deferred to cron", evaluateError.message);
    } catch (error) {
      console.error("Lead failure alert reporting failed", error);
    }
  };

  const rawBody = await req.text();
  if (rawBody.length > 12_000) return respond({ ok: false, error: "request_too_large" }, 413);
  const body = (() => { try { return JSON.parse(rawBody); } catch { return null; } })();
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return respond({ ok: false, error: "invalid_request" }, 400);
  }

  const fullName = typeof body.full_name === "string" ? body.full_name.trim() : "";
  const companyName = typeof body.company_name === "string" ? body.company_name.trim() : "";
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const phone = typeof body.phone === "string" ? body.phone.trim() : "";
  const message = typeof body.message === "string" ? body.message.trim() : "";
  const interestedIn = typeof body.interested_in === "string" ? body.interested_in : "crm";
  const source = typeof body.source === "string" && allowedSources.has(body.source) ? body.source : "website";
  const referrer = typeof body.referrer === "string" ? body.referrer.slice(0, 2048) : null;

  if (!fullName || fullName.length > 160 || !companyName || companyName.length > 160 ||
      !emailPattern.test(email) || email.length > 254 || phone.length > 40 ||
      message.length > 2000 || !allowedInterests.has(interestedIn)) {
    return respond({ ok: false, error: "invalid_lead_details" }, 400);
  }

  // Missing client IP is a failed security check, not a reason to bypass the limit.
  const forwardedFor = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  const clientIp = req.headers.get("cf-connecting-ip") ??
    req.headers.get("x-real-ip") ?? forwardedFor;
  if (!clientIp) { await reportFailure(); return respond({ ok: false, error: "rate_limit_unavailable" }, 503); }

  const keyHash = await hashIp(clientIp + ":lead-capture", serviceKey);
  const { data: rateRows, error: rateError } = await admin.rpc(
    "consume_platform_event_rate_limit",
    { p_key_hash: keyHash },
  );
  const verdict = Array.isArray(rateRows) ? rateRows[0] : rateRows;
  if (rateError || !verdict || typeof verdict.allowed !== "boolean") {
    console.error("Platform lead rate-limit check failed", rateError?.message ?? "invalid verdict");
    await reportFailure();
    return respond({ ok: false, error: "rate_limit_unavailable" }, 503);
  }
  if (!verdict.allowed) {
    return respond({
      ok: false,
      error: "rate_limited",
      retry_after: Number(verdict.retry_after) || 900,
    }, 429);
  }

  let businessId: string | null = null;
  const authorization = req.headers.get("authorization");
  const token = authorization?.replace(/^Bearer\s+/i, "") ?? "";
  const configuredAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ??
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
  const isAnonymousCredential = (candidate: string) => {
    if (!candidate) return true;
    if (candidate.startsWith("sb_publishable_") || candidate === configuredAnonKey) return true;
    // Older Supabase anon keys are JWTs with role=anon and may be copied into
    // Authorization by the client even when there is no signed-in user.
    try {
      const payloadPart = candidate.split(".")[1];
      if (!payloadPart) return false;
      const normalized = payloadPart.replace(/-/g, "+").replace(/_/g, "/");
      const payload = JSON.parse(atob(normalized.padEnd(Math.ceil(normalized.length / 4) * 4, "=")));
      return payload.role === "anon";
    } catch {
      return false;
    }
  };

  if (!isAnonymousCredential(token)) {
    const { data: { user }, error: authError } = await admin.auth.getUser(token);
    if (authError || !user) {
      if (authError && Number(authError.status) >= 500) {
        await reportFailure();
        return respond({ ok: false, error: "authentication_service_unavailable" }, 503);
      }
      return respond({ ok: false, error: "unauthorized" }, 401);
    }

    const requestedBusinessId = typeof body.business_id === "string" ? body.business_id : "";
    if (requestedBusinessId) {
      const { data: membership, error: membershipError } = await admin
        .from("staff")
        .select("id")
        .eq("user_id", user.id)
        .eq("business_id", requestedBusinessId)
        .eq("active", true)
        .maybeSingle();

      if (membershipError) {
        await reportFailure();
        return respond({ ok: false, error: "business_membership_check_unavailable" }, 503);
      }
      if (!membership) return respond({ ok: false, error: "business_access_denied" }, 403);
      businessId = requestedBusinessId;
    }
  } else if (body.business_id != null) {
    // Anonymous callers cannot select a tenant to receive the lead.
    return respond({ ok: false, error: "business_access_denied" }, 403);
  }

  const { data: lead, error: insertError } = await admin
    .from("leads")
    .insert({
      business_id: businessId,
      full_name: fullName,
      company_name: companyName,
      email,
      phone: phone || null,
      message: message || null,
      interested_in: interestedIn,
      source,
      referrer,
      metadata: {
        user_agent: req.headers.get("user-agent")?.slice(0, 512) ?? null,
        intake: "contact_form",
      },
      status: "new",
    })
    .select("id, created_at")
    .single();

  if (insertError || !lead) {
    console.error("Platform lead insert failed", insertError?.message ?? "missing row");
    await reportFailure(businessId);
    return respond({ ok: false, error: "lead_save_failed" }, 500);
  }

  return respond({ ok: true, id: lead.id, created_at: lead.created_at }, 201);
});
