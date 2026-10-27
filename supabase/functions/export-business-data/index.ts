import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
// Service-role client: bypasses RLS, so it is used ONLY for the reads that have
// already been authorized, never to resolve the caller. `auth.uid()` is NULL on
// this client, so any JWT-dependent function called through it returns nothing.
const admin = createClient(url, serviceKey);

const PAGE_SIZE = 1000;
const MAX_ARTIFACT_BYTES = 45 * 1024 * 1024;
// A business-wide export reads every table and streams a large artifact, so it
// is the most expensive single request in the product. Ten per hour per business
// is far above any legitimate use and far below what an abuse loop would need.
const EXPORTS_PER_HOUR = 10;
const EXCLUDED = new Set([
  "audit_logs","data_exports","api_keys","payment_gateways","payment_providers",
  "sso_connections","sso_providers","social_integrations","sms_integrations",
  "integrations","webhooks","business_entitlements","business_subscriptions"
]);

function jsonLine(value: unknown) {
  return JSON.stringify(value) + "\n";
}

function safeFilename(value: string) {
  return value.replace(/[^a-zA-Z0-9._-]/g, "_");
}

// CORS. This function is invoked from the browser (src/pages/DataExport.tsx via
// supabase.functions.invoke), so it is a cross-origin request that must pass a
// preflight. Without these headers the preflight fails and the export journey is
// unreachable from the app regardless of whether the function is deployed.
const ALLOWED_ORIGINS = new Set([
  "https://avenize.com", "https://www.avenize.com", "https://app.avenize.com",
  "https://avenize.riverwayse.com", "https://www.avenize.riverwayse.com",
]);
const getCorsHeaders = (origin: string | null = null): Record<string, string> => ({
  "Access-Control-Allow-Origin":
    origin && ALLOWED_ORIGINS.has(origin) ? origin : "https://app.avenize.com",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});

// Every response leaves through here, so a failure can never be the one path
// that lacks CORS (which would surface to the user as an opaque network error
// rather than the real reason).
function withCors(res: Response, origin: string | null): Response {
  const headers = new Headers(res.headers);
  for (const [k, v] of Object.entries(getCorsHeaders(origin))) headers.set(k, v);
  return new Response(res.body, { status: res.status, statusText: res.statusText, headers });
}

Deno.serve(async (req) => {
  const origin = req.headers.get("Origin");
  try {
    const res = await handle(req);
    return withCors(res, origin);
  } catch (error) {
    console.error("export-business-data unhandled error", error);
    return withCors(
      Response.json({ ok: false, error: "export_failed" }, { status: 500 }),
      origin,
    );
  }
});

async function handle(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204 });
  if (req.method !== "POST") return new Response("Method Not Allowed", { status: 405 });

  const auth = req.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return new Response("Unauthorized", { status: 401 });
  const token = auth.slice("Bearer ".length);

  const { data: userData, error: userError } = await admin.auth.getUser(token);
  if (userError || !userData.user) return new Response("Unauthorized", { status: 401 });

  const userId = userData.user.id;

  // The caller's identity must be resolved with a client that carries THEIR jwt.
  // The service-role client has no jwt, so `auth.uid()` is NULL on it and every
  // JWT-dependent helper (get_current_staff, can_export_*) returns nothing —
  // which denied every export, including a legitimate owner's.
  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: staffRows, error: staffError } = await userClient
    .rpc("get_current_staff");

  const staff = Array.isArray(staffRows) ? staffRows[0] : staffRows;
  if (staffError || !staff?.business_id) return new Response("Business membership required", { status: 403 });

  // A caller may belong to more than one business. `get_current_staff()` returns
  // one row per membership, so the business being exported must be named
  // explicitly and then checked against the caller's own memberships — never
  // inferred from an arbitrary row.
  let body: { businessId?: unknown } = {};
  try {
    body = await req.clone().json();
  } catch {
    body = {};
  }
  const requestedBusinessId = typeof body.businessId === "string" ? body.businessId : null;

  const { data: membershipRows, error: membershipError } = await userClient
    .from("staff")
    .select("business_id")
    .eq("user_id", userId);

  if (membershipError) {
    console.error("membership lookup failed", membershipError);
    return Response.json({ ok: false, error: "membership_lookup_failed" }, { status: 500 });
  }

  const memberBusinessIds = (membershipRows ?? []).map((r: { business_id: string }) => r.business_id);
  const businessId = requestedBusinessId ?? memberBusinessIds[0] ?? staff.business_id;

  if (!memberBusinessIds.includes(businessId)) {
    return Response.json({ ok: false, error: "not_a_member_of_business" }, { status: 403 });
  }

  // P0-3: membership alone is not export authority. This function runs with the
  // service-role key and therefore bypasses RLS, so the role check must happen
  // here or a plain `staff` member can dump every business table. The roles match
  // the existing client matrix in src/lib/permissions.ts (only owner/admin hold a
  // business-wide backup; owner/admin/manager hold entity-scoped export).
  const { data: mayExport, error: authzError } = await userClient
    .rpc("can_export_business_data", { p_business_id: businessId });

  if (authzError) {
    console.error("export authorization check failed", authzError);
    return Response.json({ ok: false, error: "authorization_check_failed" }, { status: 500 });
  }
  if (mayExport !== true) {
    return Response.json({ ok: false, error: "export_not_permitted" }, { status: 403 });
  }

  // Rate limit AFTER authorization so an unprivileged caller cannot consume the
  // business's allowance, and BEFORE any table is read so a rejected request
  // costs nothing. Keyed on the business and counted in Postgres, so the limit
  // holds across Worker instances and isolates tenants from each other.
  // Fail CLOSED: an unavailable limiter must not become unlimited export access.
  const { data: exportAllowed, error: exportLimitError } = await admin.rpc("check_edge_rate_limit", {
    p_identifier: businessId,
    p_action: "business_export",
    p_max_attempts: EXPORTS_PER_HOUR,
    p_window_seconds: 3600,
  });

  if (exportLimitError) {
    console.error("export rate limit check failed", exportLimitError);
    return Response.json({ ok: false, error: "rate_limit_unavailable" }, { status: 503 });
  }
  if (exportAllowed !== true) {
    return Response.json(
      { ok: false, error: "export_rate_limited" },
      { status: 429, headers: { "Retry-After": "600" } },
    );
  }

  const { data: tables, error: tableError } = await userClient.rpc("list_exportable_business_tables");
  if (tableError) {
    console.error("table discovery failed", tableError);
    return Response.json({ ok: false, error: "table_discovery_failed" }, { status: 500 });
  }

  const tableNames = (tables ?? [])
    .map((r: { table_name: string }) => r.table_name)
    .filter((name: string) => !EXCLUDED.has(name));

  const exportId = crypto.randomUUID();
  const createdAt = new Date().toISOString();
  const filename = `avenize-business-export-${new Date().toISOString().replace(/[:.]/g, "-")}.jsonl.gz`;
  const storagePath = `${userId}/${businessId}/${exportId}/${filename}`;

  const { error: insertError } = await admin.from("data_exports").insert({
    id: exportId,
    business_id: businessId,
    user_id: userId,
    export_type: "backup",
    entity_type: "all",
    format: "jsonl.gz",
    status: "processing",
    export_version: "business-v1",
    export_scope: "business",
    included_tables: tableNames,
    excluded_tables: Array.from(EXCLUDED),
    file_name: filename,
    expires_at: new Date(Date.now() + 7 * 86400000).toISOString(),
  });

  if (insertError) {
    console.error("export record insert failed", insertError);
    return Response.json({ ok: false, error: "export_record_failed" }, { status: 500 });
  }

  const encoder = new TextEncoder();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  let totalRecords = 0;
  const tableCounts: Record<string, number> = {};
  const skippedTables: Array<{ table: string; reason: string }> = [];

  const addChunk = (text: string) => {
    const bytes = encoder.encode(text);
    totalBytes += bytes.byteLength;
    if (totalBytes > MAX_ARTIFACT_BYTES) {
      throw new Error("EXPORT_TOO_LARGE");
    }
    chunks.push(bytes);
  };

  try {
    addChunk(jsonLine({
      __avenize_export: "business-v1",
      export_id: exportId,
      business_id: businessId,
      created_at: createdAt,
      format: "ndjson",
      tables: tableNames,
      excluded_tables: Array.from(EXCLUDED),
    }));

    for (const table of tableNames) {
      let offset = 0;
      let count = 0;
      while (true) {
        const { data, error } = await admin
          .from(table)
          .select("*")
          .eq("business_id", businessId)
          .range(offset, offset + PAGE_SIZE - 1);

        if (error) {
          skippedTables.push({ table, reason: "query_failed" });
          break;
        }

        if (!data?.length) break;

        for (const row of data) {
          addChunk(jsonLine({ __entity: table, data: row }));
          count++;
          totalRecords++;
        }

        if (data.length < PAGE_SIZE) break;
        offset += PAGE_SIZE;
      }
      tableCounts[table] = count;
    }

    const raw = new Uint8Array(totalBytes);
    let cursor = 0;
    for (const chunk of chunks) {
      raw.set(chunk, cursor);
      cursor += chunk.byteLength;
    }

    const compressed = await new Response(
      new Blob([raw]).stream().pipeThrough(new CompressionStream("gzip"))
    ).arrayBuffer();

    if (compressed.byteLength > MAX_ARTIFACT_BYTES) {
      throw new Error("EXPORT_TOO_LARGE");
    }

    const { error: uploadError } = await admin.storage
      .from("data-exports")
      .upload(storagePath, compressed, {
        contentType: "application/gzip",
        cacheControl: "3600",
        upsert: false,
      });

    if (uploadError) throw uploadError;

    const manifest = {
      export_id: exportId,
      export_version: "business-v1",
      business_id: businessId,
      created_at: createdAt,
      completed_at: new Date().toISOString(),
      format: "jsonl.gz",
      total_records: totalRecords,
      included_tables: tableNames,
      table_counts: tableCounts,
      excluded_tables: Array.from(EXCLUDED),
      skipped_tables: skippedTables,
      complete: skippedTables.length === 0,
    };

    await admin.from("data_exports").update({
      status: skippedTables.length ? "failed" : "completed",
      storage_path: storagePath,
      file_size_bytes: compressed.byteLength,
      record_count: totalRecords,
      completed_at: new Date().toISOString(),
      error_message: skippedTables.length ? "One or more exportable tables could not be read." : null,
      filters: { manifest },
    }).eq("id", exportId);

    if (skippedTables.length) {
      return Response.json({ ok: false, export_id: exportId, status: "failed", manifest }, { status: 422 });
    }

    const { data: signed, error: signedError } = await admin.storage
      .from("data-exports")
      .createSignedUrl(storagePath, 3600, { download: filename });

    if (signedError) throw signedError;

    return Response.json({
      ok: true,
      export_id: exportId,
      status: "completed",
      record_count: totalRecords,
      table_count: tableNames.length,
      download_url: signed.signedUrl,
      expires_in: 3600,
      manifest,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "export_failed";
    const tooLarge = message === "EXPORT_TOO_LARGE";
    await admin.from("data_exports").update({
      status: "failed",
      completed_at: new Date().toISOString(),
      error_message: tooLarge
        ? "Export artifact exceeded the server-side artifact limit. Use scoped exports to split the data."
        : "Server-side export failed.",
    }).eq("id", exportId);

    console.error("data export failed", exportId, error);
    return Response.json({
      ok: false,
      export_id: exportId,
      error: tooLarge ? "export_too_large" : "export_failed",
    }, { status: tooLarge ? 413 : 500 });
  }
}
