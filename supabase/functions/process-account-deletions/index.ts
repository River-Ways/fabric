import "jsr:@supabase/functions-js/edge-runtime.d.ts";

// Account deletion is intentionally fail-closed until the complete personal-data
// purge/pseudonymization workflow, multi-business ownership transfer, legal-hold
// checks, downstream processor deletion, backup lifecycle and completion evidence
// are implemented and independently verified.
//
// The old processor deleted only auth.users and then marked the request completed.
// The scheduled cron job is removed by the append-only pause migration. Keep this
// endpoint inert as defense in depth; do not re-enable it by setting a secret.

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204 });
  }
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }
  return Response.json(
    {
      ok: false,
      error: "account_deletion_processor_disabled",
      message: "Your request remains pending privacy review. No personal data has been erased.",
    },
    { status: 503 },
  );
});
