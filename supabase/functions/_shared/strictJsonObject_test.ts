import { assertEquals } from './test-assert.ts';
import {
  parseStrictJsonObject,
  parseStrictJsonObjectText,
  readBoundedRawBody,
  rejectUnknownFields,
} from "./strictJsonObject.ts";

Deno.test("strict JSON parser accepts a JSON object", async () => {
  const result = await parseStrictJsonObject(new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ action: "status" }),
  }));
  assertEquals(result, { ok: true, value: { action: "status" } });
});

Deno.test("strict JSON parser rejects malformed JSON and non-object payloads", async () => {
  const malformed = await parseStrictJsonObject(new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: "{",
  }));
  const array = await parseStrictJsonObject(new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: "[]",
  }));
  assertEquals(malformed.ok, false);
  assertEquals(array.ok, false);
});

Deno.test("strict JSON parser rejects wrong content type and oversized payloads", async () => {
  const wrongType = await parseStrictJsonObject(new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "text/plain" },
    body: "{}",
  }));
  const oversized = await parseStrictJsonObject(new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ payload: "x".repeat(20_000) }),
  }));
  assertEquals(wrongType.ok, false);
  assertEquals(oversized.ok, false);
});

Deno.test("unknown fields are rejected by action-specific allowlists", () => {
  assertEquals(rejectUnknownFields({ action: "cancel", role: "owner" }, ["action"]), ["role"]);
  assertEquals(rejectUnknownFields({ action: "createCheckout", planCode: "starter" }, [
    "action", "planCode",
  ]), []);
});

Deno.test("signed webhook raw-body reader preserves bounded UTF-8 text", async () => {
  const raw = '{"event_type":"transaction.completed","data":{"id":"txn_123"}}';
  const request = new Request("https://example.test", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: raw,
  });
  const result = await readBoundedRawBody(request, 256);
  assertEquals(result, { ok: true, value: raw });
  if (result.ok) {
    assertEquals(parseStrictJsonObjectText(result.value, 256), {
      ok: true,
      value: { event_type: "transaction.completed", data: { id: "txn_123" } },
    });
  }
});

Deno.test("signed webhook parser rejects oversized, malformed, and non-object bodies", async () => {
  const oversized = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    body: "x".repeat(32),
  }), 16);
  assertEquals(oversized, { ok: false, status: 413, error: "Request body is too large" });
  assertEquals(parseStrictJsonObjectText("{"), {
    ok: false,
    status: 400,
    error: "Request body must be valid JSON",
  });
  assertEquals(parseStrictJsonObjectText("[]"), {
    ok: false,
    status: 400,
    error: "Request body must be a JSON object",
  });
});

Deno.test("signed webhook reader rejects an oversized declared content length before reading", async () => {
  const request = new Request("https://example.test", {
    method: "POST",
    body: "{}",
  });
  request.headers.set("content-length", "32");
  const result = await readBoundedRawBody(request, 16);
  assertEquals(result, { ok: false, status: 413, error: "Request body is too large" });
});

Deno.test("signed webhook reader preserves a UTF-8 BOM byte-for-byte for signature verification", async () => {
  const raw = "\uFEFF{}";
  const result = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    body: raw,
  }), 16);
  assertEquals(result, { ok: true, value: raw });
});
