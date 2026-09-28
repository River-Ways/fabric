import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const MAX = 50;
const TIMEOUT = 30_000;

function blocked(url: string) {
  try {
    const u = new URL(url);
    if (u.protocol !== "https:") return true;
    const h = u.hostname.toLowerCase();
    return h === "localhost" || h.endsWith(".local") || h.endsWith(".internal") ||
      /^127\.|^10\.|^192\.168\.|^169\.254\.|^172\.(1[6-9]|2\d|3[01])\./.test(h) ||
      /^(fc|fd|fe8)/i.test(h);
  } catch { return true; }
}

async function publicHost(host: string) {
  if (blocked("https://" + host)) return false;
  if (/^\d{1,3}(?:\.\d{1,3}){3}$/.test(host)) return true;
  try {
    const [a, aaaa] = await Promise.all([
      Deno.resolveDns(host, "A").catch(() => [] as string[]),
      Deno.resolveDns(host, "AAAA").catch(() => [] as string[]),
    ]);
    return [...a, ...aaaa].length > 0;
  } catch { return false; }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method Not Allowed", { status: 405 });

  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    const secret = req.headers.get("x-internal-secret");
    const check = await supabase.rpc("verify_webhook_dispatch_secret", { p_secret: secret });
    if (!secret || check.error || check.data !== true) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    const query = await supabase
      .from("webhook_deliveries")
      .select("id,webhook_id,event_type,payload,attempt,next_retry_at,webhooks!inner(id,url,auth_type,auth_header,auth_value,is_active,retry_count,retry_delay,timeout)")
      .eq("status", "pending")
      .or("next_retry_at.is.null,next_retry_at.lte.now()")
      .order("created_at", { ascending: true })
      .limit(MAX);

    if (query.error) throw query.error;

    let successful = 0;
    let failed = 0;

    for (const delivery of query.data ?? []) {
      const webhook = Array.isArray(delivery.webhooks) ? delivery.webhooks[0] : delivery.webhooks;

      if (!webhook || !webhook.is_active) {
        await supabase.from("webhook_deliveries").update({
          status: "failed",
          response_body: "Webhook inactive or missing",
        }).eq("id", delivery.id).eq("status", "pending");
        failed++;
        continue;
      }

      const claim = await supabase.from("webhook_deliveries")
        .update({ status: "processing" })
        .eq("id", delivery.id)
        .eq("status", "pending")
        .select("id")
        .maybeSingle();

      if (claim.error || !claim.data) continue;

      const started = Date.now();
      let status: number | null = null;
      let responseBody: string | null = null;
      let errorMessage: string | null = null;
      let success = false;

      try {
        const target = new URL(webhook.url);
        if (blocked(webhook.url) || !(await publicHost(target.hostname))) {
          throw new Error("Blocked: internal or non-public webhook URL");
        }

        const timestamp = new Date().toISOString();
        const headers: Record<string, string> = {
          "Content-Type": "application/json",
          "X-Avenize-Event": delivery.event_type,
          "X-Avenize-Timestamp": timestamp,
          "User-Agent": "Avenize-Webhook/1.0",
        };

        if (webhook.auth_type && webhook.auth_type !== "none" && webhook.auth_value) {
          const name = webhook.auth_header || "Authorization";
          headers[name] = webhook.auth_type === "bearer"
            ? `Bearer ${webhook.auth_value}`
            : webhook.auth_type === "basic"
              ? `Basic ${webhook.auth_value}`
              : webhook.auth_value;
        }

        const response = await fetch(webhook.url, {
          method: "POST",
          headers,
          body: JSON.stringify({
            event: delivery.event_type,
            payload: delivery.payload,
            timestamp,
          }),
          signal: AbortSignal.timeout(
            Math.min(Math.max(Number(webhook.timeout || TIMEOUT), 1000), TIMEOUT),
          ),
        });

        status = response.status;
        success = response.ok;
        if (!success) {
          responseBody = (await response.text()).slice(0, 8192);
          errorMessage = `HTTP ${response.status}: ${response.statusText}`;
        }
      } catch (error) {
        errorMessage = error instanceof Error ? error.message : "Unknown webhook error";
      }

      const attempt = Number(delivery.attempt || 1);
      const maxAttempts = Number(webhook.retry_count ?? 3) + 1;
      const retry = !success && attempt < maxAttempts;
      const delay = Math.max(Number(webhook.retry_delay ?? 60), 1);

      await supabase.from("webhook_deliveries").update({
        status: success ? "delivered" : retry ? "pending" : "failed",
        response_status: status,
        response_body: responseBody || errorMessage,
        response_time: Date.now() - started,
        attempt: attempt + (retry ? 1 : 0),
        next_retry_at: retry
          ? new Date(Date.now() + delay * 1000 * Math.pow(2, attempt - 1)).toISOString()
          : null,
      }).eq("id", delivery.id);

      await supabase.from("webhook_logs").insert({
        webhook_id: webhook.id,
        event: delivery.event_type,
        status: success ? "success" : "failed",
        response_status: status,
        response_body: responseBody || errorMessage,
        duration_ms: Date.now() - started,
      });

      await supabase.from("webhooks").update({
        last_triggered_at: new Date().toISOString(),
        last_success_at: success ? new Date().toISOString() : undefined,
        last_error: success ? null : errorMessage,
      }).eq("id", webhook.id);

      success ? successful++ : failed++;
    }

    return Response.json({
      processed: query.data?.length ?? 0,
      successful,
      failed,
    });
  } catch (error) {
    console.error("Webhook delivery dispatcher error", error);
    return Response.json({
      error: error instanceof Error ? error.message : "Unknown error",
    }, { status: 500 });
  }
});
