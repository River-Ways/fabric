import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(url, serviceKey);

type DeletionClaim = { request_id: string; user_id: string; email: string | null };

async function finalize(requestId: string, success: boolean, note: string) {
  // Retry once for transient PostgREST/network failures. The SQL operation is
  // idempotent, so a lost response cannot create a second destructive action.
  let lastError: unknown;
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const { error } = await admin.rpc("finalize_account_deletion", {
      p_request_id: requestId,
      p_success: success,
      p_note: note,
    });
    if (!error) return true;
    lastError = error;
  }
  console.error("privacy finalize failed", requestId, lastError);
  return false;
}

async function authUserExists(userId: string): Promise<boolean | null> {
  const { data, error } = await admin.auth.admin.getUserById(userId);
  if (!error) return Boolean(data.user);
  if (error.status === 404 && error.code === 'user_not_found') return false;
  console.error("privacy auth lookup failed", userId, error);
  return null;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }
  if ((req.headers.get("authorization") ?? "") !== `Bearer ${serviceKey}`) {
    return new Response("Unauthorized", { status: 401 });
  }

  const { data: claims, error } = await admin.rpc("claim_account_deletion_requests", {
    p_limit: 25,
  });
  if (error) {
    console.error("privacy claim failed", error);
    return Response.json({ ok: false, error: "claim_failed" }, { status: 500 });
  }

  let completed = 0;
  let deferred = 0;
  for (const claim of (claims ?? []) as DeletionClaim[]) {
    // A previous attempt may have deleted the Auth identity but failed to
    // persist the completion status. Reconcile that state before retrying.
    const exists = await authUserExists(claim.user_id);
    if (exists === null) {
      deferred += 1;
      await finalize(claim.request_id, false, "Auth identity state could not be verified; request deferred for safe retry.");
      continue;
    }
    if (!exists) {
      if (await finalize(claim.request_id, true, "Auth identity was already absent; deletion completion reconciled idempotently.")) {
        completed += 1;
      } else {
        deferred += 1;
      }
      continue;
    }

    const { error: deleteError } = await admin.auth.admin.deleteUser(claim.user_id);
    if (deleteError) {
      // A concurrent/previous successful delete is success only when a fresh
      // lookup confirms the identity is now absent.
      const remains = await authUserExists(claim.user_id);
      if (remains === false) {
        if (await finalize(claim.request_id, true, "Auth identity confirmed absent after delete retry.")) completed += 1;
        else deferred += 1;
      } else {
        deferred += 1;
        await finalize(
          claim.request_id,
          false,
          remains === null
            ? "Auth deletion result is uncertain; request deferred for manual verification."
            : "Auth deletion failed; request returned to the queue for retry.",
        );
      }
      continue;
    }

    if (await finalize(claim.request_id, true, "Personal account authentication record deleted and confirmed by privacy processor.")) {
      completed += 1;
    } else {
      // Keep in_review: the stale-claim lease makes this recoverable on the
      // next scheduled run, which will observe the absent Auth identity.
      deferred += 1;
    }
  }

  return Response.json({ ok: true, claimed: claims?.length ?? 0, completed, deferred });
});
