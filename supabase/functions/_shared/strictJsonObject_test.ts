import { assertEquals } from './test-assert.ts';
import { parseStrictJsonObject, rejectUnknownFields, readBoundedRawBody, parseJsonObjectText } from "./strictJsonObject.ts";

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

Deno.test("bounded raw body rejects oversized and invalid UTF-8 payloads", async () => {
  const oversized = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    body: "12345",
  }), 4);
  const invalidUtf8 = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    body: new Uint8Array([0xff]),
  }));
  assertEquals(oversized.ok, false);
  assertEquals(invalidUtf8.ok, false);
});

Deno.test("bounded raw body accepts decimal Content-Length and rejects malformed values", async () => {
  const valid = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    headers: { "content-length": "5" },
    body: "12345",
  }), 5);
  const malformed = await readBoundedRawBody(new Request("https://example.test", {
    method: "POST",
    headers: { "content-length": "five" },
    body: "{}",
  }), 5);
  assertEquals(valid.ok, true);
  assertEquals(malformed.ok, false);
});

Deno.test("signed webhook JSON parser requires an object", () => {
  assertEquals(parseJsonObjectText('{"event":"charge.success"}'), {
    ok: true,
    value: { event: "charge.success" },
  });
  assertEquals(parseJsonObjectText("[]").ok, false);
  assertEquals(parseJsonObjectText("{").ok, false);
});
