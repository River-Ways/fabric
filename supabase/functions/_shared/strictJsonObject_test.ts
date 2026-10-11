import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { parseStrictJsonObject, rejectUnknownFields } from "./strictJsonObject.ts";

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
