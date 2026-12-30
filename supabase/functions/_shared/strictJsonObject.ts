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
    const reader = request.body?.getReader();
    if (!reader) {
      return { ok: false, status: 400, error: "Request body must be valid JSON" };
    }

    const chunks: Uint8Array[] = [];
    let totalBytes = 0;
    while (true) {
      const { done, value: chunk } = await reader.read();
      if (done) break;
      totalBytes += chunk.byteLength;
      if (totalBytes > maxBytes) {
        await reader.cancel().catch(() => undefined);
        return { ok: false, status: 413, error: "Request body is too large" };
      }
      chunks.push(chunk);
    }

    const bytes = new Uint8Array(totalBytes);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
    const raw = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(bytes);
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

export type BoundedRawBodyResult =
  | { ok: true; value: string }
  | { ok: false; status: 400 | 413; error: string };

/**
 * Read a provider-signed request body with a hard byte ceiling.
 * The returned UTF-8 text is unchanged for valid UTF-8 input, so callers can
 * verify the provider signature over the original body before parsing JSON.
 */
export async function readBoundedRawBody(
  request: Request,
  maxBytes = 1_048_576,
): Promise<BoundedRawBodyResult> {
  const contentLength = request.headers.get("content-length");
  if (contentLength && /^\d+$/.test(contentLength) && Number(contentLength) > maxBytes) {
    return { ok: false, status: 413, error: "Request body is too large" };
  }

  const reader = request.body?.getReader();
  if (!reader) return { ok: false, status: 400, error: "Request body is required" };

  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > maxBytes) {
        await reader.cancel().catch(() => undefined);
        return { ok: false, status: 413, error: "Request body is too large" };
      }
      chunks.push(value);
    }
    const bytes = new Uint8Array(totalBytes);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
    return { ok: true, value: new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(bytes) };
  } catch {
    return { ok: false, status: 400, error: "Request body must be valid UTF-8" };
  }
}

/** Parse a previously bounded raw body as a JSON object after signature verification. */
export function parseStrictJsonObjectText(
  raw: string,
  maxBytes = 1_048_576,
): StrictJsonResult {
  if (new TextEncoder().encode(raw).byteLength > maxBytes) {
    return { ok: false, status: 413, error: "Request body is too large" };
  }
  let value: unknown;
  try {
    value = JSON.parse(raw);
  } catch {
    return { ok: false, status: 400, error: "Request body must be valid JSON" };
  }
  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    return { ok: false, status: 400, error: "Request body must be a JSON object" };
  }
  return { ok: true, value: value as Record<string, unknown> };
}
