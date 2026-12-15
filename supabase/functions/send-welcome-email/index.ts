// Authenticated, idempotent welcome-email enqueue endpoint.
// Recipient, display name and business are derived server-side from auth.uid();
// the caller cannot choose an email address or inject template content.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { getCorsHeaders } from "../_shared/security.ts";

function json(body: unknown, status = 200, headers: Record<string, string>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...headers, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  const corsHeaders = getCorsHeaders(req.headers.get("Origin"));

  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405, corsHeaders);
  }

  const authorization = req.headers.get("Authorization") ?? "";
  if (!/^Bearer\s+\S+$/i.test(authorization)) {
    return json({ error: "Unauthorized" }, 401, corsHeaders);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseUrl || !anonKey) {
    return json({ error: "Email service is temporarily unavailable" }, 503, corsHeaders);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } },
  });

  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user || !authData.user.email_confirmed_at) {
    return json({ error: "A confirmed account is required" }, 401, corsHeaders);
  }

  const { data, error } = await userClient.rpc("enqueue_welcome_email");
  if (error) {
    // Do not return database details, recipient addresses or provider secrets.
    console.error("Welcome email enqueue failed:", error.code ?? "unknown");
    return json({ error: "Could not queue the welcome email" }, 500, corsHeaders);
  }

  if (data?.error === "email_not_confirmed" || data?.error === "active_business_membership_required") {
    return json({ error: "Complete account confirmation and workspace setup first" }, 403, corsHeaders);
  }
  if (data?.error === "not_authenticated" || data?.error === "account_not_found") {
    return json({ error: "Unauthorized" }, 401, corsHeaders);
  }

  return json(data ?? { ok: true, status: "queued" }, 200, corsHeaders);
});
