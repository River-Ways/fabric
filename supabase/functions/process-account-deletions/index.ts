import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { hasValidSecretHeader } from "../_shared/request-secret.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const cronSecret = Deno.env.get("ACCOUNT_DELETION_CRON_SECRET");

  if (!url || !serviceKey || !cronSecret) {
    return Response.json({ ok: false, error: "processor_not_configured" }, { status: 503 });
  }

  // The scheduler uses a dedicated Vault secret. Do not use the service-role
  // key as the HTTP credential for this endpoint.
  if (!hasValidSecretHeader(req.headers, "authorization", `Bearer ${cronSecret}`)) {
    return new Response("Unauthorized", { status: 401 });
  }

  const admin = createClient(url, serviceKey);
  const { data: claims, error } = await admin.rpc("claim_account_deletion_requests", {
    p_limit: 25,
  });

  if (error) {
    console.error("privacy claim failed", error);
    return Response.json({ ok: false, error: "claim_failed" }, { status: 500 });
  }

  let completed = 0;
  let deferred = 0;

  for (const request of claims ?? []) {
    const deletion = await admin.auth.admin.deleteUser(request.user_id);

    if (deletion.error) {
      deferred++;
      await admin.rpc("finalize_account_deletion", {
        p_request_id: request.request_id,
        p_success: false,
        p_note: `Auth deletion failed: ${deletion.error.message}`,
      });
      continue;
    }

    const finalized = await admin.rpc("finalize_account_deletion", {
      p_request_id: request.request_id,
      p_success: true,
      p_note: "Personal account authentication record deleted by privacy processor.",
    });

    if (finalized.error) {
      console.error("privacy finalize failed", request.request_id, finalized.error);
      deferred++;
    } else {
      completed++;
    }
  }

  return Response.json({
    ok: true,
    claimed: claims?.length ?? 0,
    completed,
    deferred,
  });
});
