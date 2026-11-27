import test from "node:test";
import assert from "node:assert/strict";
import {
  listRepositories,
  listSupportedModels,
  listAgents,
  verifyAvenizeRepositoryAccess
} from "./openhands-cloud-client.mjs";

function response(payload, status = 200) {
  return {
    ok: status >= 200 && status < 300,
    status,
    async json() { return payload; }
  };
}

test("requires an API key before making a request", async () => {
  let called = false;
  await assert.rejects(
    listRepositories({ apiKey: "", fetchImpl: async () => { called = true; } }),
    /API key is required/
  );
  assert.equal(called, false);
});

test("uses the documented session-key header and fixed OpenHands origin", async () => {
  let seen;
  await listRepositories({
    apiKey: "test-session-api-key-123456",
    fetchImpl: async (url, init) => {
      seen = { url: String(url), init };
      return response([]);
    }
  });
  assert.equal(seen.url, "https://app.all-hands.dev/api/user/repositories?selected_provider=github&per_page=100");
  assert.equal(seen.init.headers["X-Session-API-Key"], "test-session-api-key-123456");
  assert.equal(seen.init.method, "GET");
  assert.equal(seen.init.redirect, "error");
  assert.equal(seen.init.cache, "no-store");
});

test("confirms only the expected private Avenize repository", async () => {
  const result = await verifyAvenizeRepositoryAccess({
    apiKey: "test-session-api-key-123456",
    fetchImpl: async () => response([
      { full_name: "other/repo", git_provider: "github", is_public: false },
      { full_name: "akinsify00511-cpu/fabric", git_provider: "github", is_public: false, main_branch: "main" }
    ])
  });
  assert.deepEqual(result, {
    connected: true,
    repository: "akinsify00511-cpu/fabric",
    visibility: "private",
    defaultBranch: "main",
    provider: "github"
  });
});

test("fails closed when the private repository is absent or public", async () => {
  await assert.rejects(
    verifyAvenizeRepositoryAccess({
      apiKey: "test-session-api-key-123456",
      fetchImpl: async () => response([])
    }),
    /cannot see the required Avenize repository/
  );
  await assert.rejects(
    verifyAvenizeRepositoryAccess({
      apiKey: "test-session-api-key-123456",
      fetchImpl: async () => response([
        { full_name: "akinsify00511-cpu/fabric", git_provider: "github", is_public: true }
      ])
    }),
    /not reported as private/
  );
});

test("does not leak provider response bodies on HTTP errors", async () => {
  await assert.rejects(
    listRepositories({
      apiKey: "test-session-api-key-123456",
      fetchImpl: async () => response({ detail: "sensitive echoed payload" }, 403)
    }),
    (error) => error.message === "OpenHands API returned HTTP 403." &&
      !error.message.includes("sensitive")
  );
});

test("validates models and agent response shapes", async () => {
  const queue = [
    response(["model-a", "model-b"]),
    response(["CodeActAgent"])
  ];
  const fetchImpl = async () => queue.shift();
  assert.deepEqual(await listSupportedModels({ apiKey: "test-session-api-key-123456", fetchImpl }), ["model-a", "model-b"]);
  assert.deepEqual(await listAgents({ apiKey: "test-session-api-key-123456", fetchImpl }), ["CodeActAgent"]);
});
