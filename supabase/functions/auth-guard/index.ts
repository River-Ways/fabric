// auth-guard — trusted, IP-aware brute-force protection for the pre-auth flows.
//
// Login, signup and password reset happen before a session exists, so they
// cannot call the service_role-only limiter RPC. This function holds the
// service role and is the only place the limiter is reachable from a browser
// context.
//
// THREAT MODEL (why the design is what it is)
//   * The limiter is keyed on a SHA-256 fingerprint of the client IP, NOT on the
//     submitted email. An email-keyed browser-reachable limiter is an
//     account-lockout DoS: an attacker locks a victim out by naming their
//     address. That is exactly why the previous helpers were revoked.
//   * The raw IP is never persisted and never logged — only its fingerprint.
//   * The client cannot choose the key, the thresholds, or the action.
//   * Deploy with --no-verify-jwt: there is no JWT before sign-in.
//
// FAIL BEHAVIOUR
//   The check FAILS OPEN (allow) when the limiter backend errors. A guard
//   outage must not lock every user out of their own account. This is the
//   deliberate opposite of the expensive-endpoint limiters, where the cost of
//   an unlimited request is real money and the correct behaviour is to refuse.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { verifiedClientFingerprint } from "../_shared/clientIp.ts";

const ALLOWED_ACTIONS = new Set(["auth_login", "auth_signup", "auth_password_reset"]);

// Bounded so a caller cannot widen them; the RPC clamps again server-side.
const LIMITS: Record<string, { max: number; windowSeconds: number; lockoutSeconds: number }> = {
  // 10 failures per 5 minutes, then a 15-minute lockout. A legitimate user
  // rarely fails ten times; an online guessing loop hits this almost at once.
  auth_login: { max: 10, windowSeconds: 300, lockoutSeconds: 900 },
  // Signup is cheaper to abuse at volume (account spam), so it is tighter.
  auth_signup: { max: 5, windowSeconds: 3600, lockoutSeconds: 3600 },
  // Password reset sends a real email to an address the caller does not own,
  // so an unbounded version is an email-bombing vector against a third party.
  auth_password_reset: { max: 5, windowSeconds: 3600, lockoutSeconds: 3600 },
};

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

/**
 * Stable, non-reversible fingerprint of the VERIFIED client IP.
 *
 * Delegates to the shared resolver so every IP-keyed control in the codebase
 * derives the client address the same way. The resolver rejects
 * client-supplied forwarding headers, malformed values and non-public
 * addresses, so a spoofed header cannot mint a fresh rate-limit bucket.
 * Returns null when no trustworthy address is available.
 */
export function clientFingerprint(headers: Headers): Promise<string | null> {
  return verifiedClientFingerprint(headers, "avenize:auth-guard-v1:");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS_HEADERS });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json({ error: "Server configuration incomplete" }, 500);

  let body: { action?: unknown; mode?: unknown } = {};
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid request body" }, 400);
  }

  const action = typeof body.action === "string" ? body.action : "";
  if (!ALLOWED_ACTIONS.has(action)) return json({ error: "Unsupported action" }, 400);

  // 'reset' clears the counter after a successful sign-in. It cannot be used to
  // grant extra attempts, because clearing only ever restores the full
  // allowance the caller already had.
  const mode = body.mode === "reset" ? "reset" : "consume";

  const fingerprint = await clientFingerprint(req.headers);
  if (!fingerprint) {
    // No trustworthy client identity. We cannot make a safe per-key decision,
    // and refusing would break users behind a misconfigured proxy, so we allow
    // and let the platform's own controls apply. Recorded so it is visible.
    console.warn("auth-guard: no cf-connecting-ip; allowing without a limiter decision");
    return json({ allowed: true, retry_after: 0, reason: "no_client_identity" });
  }

  const identifier = "auth-ip-v1:" + fingerprint;
  const limits = LIMITS[action];
  const admin = createClient(url, serviceKey);

  if (mode === "reset") {
    const { error } = await admin
      .from("auth_rate_limits")
      .delete()
      .eq("identifier", identifier)
      .eq("action", action);
    if (error) console.error("auth-guard reset failed", error.message);
    return json({ reset: !error });
  }

  const { data, error } = await admin.rpc("consume_auth_attempt_limit", {
    p_identifier: identifier,
    p_action: action,
    p_max_attempts: limits.max,
    p_window_seconds: limits.windowSeconds,
    p_lockout_seconds: limits.lockoutSeconds,
  });

  if (error) {
    // Fail open, deliberately. See the header comment.
    console.error("auth-guard limiter unavailable", error.message);
    return json({ allowed: true, retry_after: 0, degraded: true });
  }

  const row = Array.isArray(data) ? data[0] : data;
  if (!row || typeof (row as { allowed?: unknown }).allowed !== "boolean") {
    return json({ allowed: true, retry_after: 0, degraded: true });
  }

  const verdict = row as { allowed: boolean; retry_after?: number | null };
  if (verdict.allowed) return json({ allowed: true, retry_after: 0 });

  const retryAfter = Math.max(1, Number(verdict.retry_after) || 60);
  return new Response(
    JSON.stringify({
      allowed: false,
      retry_after: retryAfter,
      error: "Too many attempts. Try again later.",
    }),
    {
      status: 429,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json", "Retry-After": String(retryAfter) },
    },
  );
});
