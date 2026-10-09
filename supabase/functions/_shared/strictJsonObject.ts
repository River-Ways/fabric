export type StrictJsonResult =
  | { ok: true; value: Record<string, unknown> }
  | { ok: false; status: 400 | 413; error: string };

export async function parseStrictJsonObject(
  request: Request,
  maxBytes = 16_384,
): Promise<StrictJsonResult> {
  const contentLength = request.headers.get("content-length");
  if (contentLength && /^\d+$/.test(contentLength) && Number(contentLength) > maxBytes) {
    return { ok: false, status: 413, error: "Request body is too large" };
  }

  const contentType = request.headers.get("content-type")?.split(";")[0].trim().toLowerCase();
  if (contentType !== "application/json") {
    return { ok: false, status: 400, error: "Content-Type must be application/json" };
  }

  let value: unknown;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).byteLength > maxBytes) {
      return { ok: false, status: 413, error: "Request body is too large" };
    }
    value = JSON.parse(raw);
  } catch {
    return { ok: false, status: 400, error: "Request body must be valid JSON" };
  }

  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    return { ok: false, status: 400, error: "Request body must be a JSON object" };
  }

  return { ok: true, value: value as Record<string, unknown> };
}

export function rejectUnknownFields(
  value: Record<string, unknown>,
  allowedFields: readonly string[],
): string[] {
  const allowed = new Set(allowedFields);
  return Object.keys(value).filter((key) => !allowed.has(key));
}
