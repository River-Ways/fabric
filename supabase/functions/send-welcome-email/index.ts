// Welcome email is sent only after an authenticated, confirmed user has
// successfully created their first Avenize workspace.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { Resend } from "https://esm.sh/resend@3.2.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY");
const FROM_EMAIL = Deno.env.get("FROM_EMAIL") ?? "Avenize <noreply@avenize.com>";
const APP_URL = Deno.env.get("APP_URL") ?? "https://avenize.com";
const ALLOWED_ORIGINS = new Set(["https://avenize.com", "https://app.avenize.com"]);

const resend = RESEND_API_KEY ? new Resend(RESEND_API_KEY) : null;

function json(body: unknown, status = 200, origin = "") {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Vary": "Origin",
  });
  if (ALLOWED_ORIGINS.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, x-client-info, apikey, content-type");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[char]!);
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin") ?? "";
  if (req.method === "OPTIONS") {
    return ALLOWED_ORIGINS.has(origin)
      ? new Response(null, { status: 204, headers: {
          "Access-Control-Allow-Origin": origin,
          "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
          "Access-Control-Allow-Methods": "POST, OPTIONS",
          "Vary": "Origin",
        } })
      : new Response(null, { status: 403 });
  }
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405, origin);
  if (origin && !ALLOWED_ORIGINS.has(origin)) return json({ error: "Origin not allowed" }, 403, origin);

  const authorization = req.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return json({ error: "Authentication required" }, 401, origin);
  }

  const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user?.id || !user.email || !user.email_confirmed_at) {
    return json({ error: "A confirmed signed-in account is required" }, 401, origin);
  }

  if (!resend) return json({ error: "Welcome email service is not configured" }, 503, origin);

  let body: { fullName?: unknown; businessName?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid request body" }, 400, origin);
  }

  const fullName = typeof body.fullName === "string" ? body.fullName.trim().slice(0, 120) : "";
  const businessName = typeof body.businessName === "string" ? body.businessName.trim().slice(0, 160) : "";
  const firstName = escapeHtml(fullName.split(/\\s+/)[0] || "there");
  const safeBusinessName = escapeHtml(businessName);
  const appUrl = APP_URL.replace(/\\/$/, "");

  try {
    const { data, error } = await resend.emails.send({
      from: FROM_EMAIL,
      to: user.email,
      subject: `Welcome to Avenize, ${firstName}!`,
      html: `<!doctype html><html><body style="font-family:Arial,sans-serif;color:#171717"><h1>Welcome to Avenize</h1><p>Hi ${firstName},</p><p>Your Avenize workspace${safeBusinessName ? ` for <strong>${safeBusinessName}</strong>` : ""} is ready. You can now manage your business, team and customers in one place.</p><p><a href="${appUrl}/app">Open your Avenize workspace</a></p><p>Need help? Visit <a href="${appUrl}/help">Avenize Help</a>.</p></body></html>`,
      text: `Welcome to Avenize, ${fullName || "there"}! Your workspace${businessName ? ` for ${businessName}` : ""} is ready. Open it at ${appUrl}/app. Need help? ${appUrl}/help`,
    });
    if (error || !data?.id) {
      console.error("Welcome email provider rejected the message");
      return json({ error: "Welcome email could not be sent" }, 502, origin);
    }
    return json({ success: true, messageId: data.id }, 200, origin);
  } catch {
    console.error("Welcome email delivery failed");
    return json({ error: "Welcome email could not be sent" }, 502, origin);
  }
});
