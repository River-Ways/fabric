const API_ORIGIN = "https://app.all-hands.dev";
const REPOSITORY = "akinsify00511-cpu/fabric";

function assertApiKey(apiKey) {
  if (typeof apiKey !== "string" || apiKey.trim().length < 16) {
    throw new TypeError("A valid OpenHands session API key is required.");
  }
}

async function getJson(path, apiKey, fetchImpl = fetch) {
  assertApiKey(apiKey);
  if (!path.startsWith("/api/") || path.includes("..") || path.includes("#")) {
    throw new TypeError("Only fixed OpenHands API paths are allowed.");
  }

  const response = await fetchImpl(new URL(path, API_ORIGIN), {
    method: "GET",
    headers: {
      Accept: "application/json",
      "X-Session-API-Key": apiKey
    },
    cache: "no-store",
    redirect: "error",
    signal: AbortSignal.timeout(10_000)
  });

  if (!response.ok) {
    // Do not include response bodies or request headers: providers may echo secrets.
    throw new Error(`OpenHands API returned HTTP ${response.status}.`);
  }

  try {
    return await response.json();
  } catch {
    throw new Error("OpenHands API returned invalid JSON.");
  }
}

export async function listRepositories({ apiKey, fetchImpl = fetch }) {
  const query = new URLSearchParams({
    selected_provider: "github",
    per_page: "100"
  });
  const payload = await getJson(`/api/user/repositories?${query}`, apiKey, fetchImpl);
  if (!Array.isArray(payload)) throw new Error("Unexpected OpenHands repositories response.");
  return payload.filter((item) =>
    item && typeof item.full_name === "string" &&
    item.git_provider === "github" &&
    typeof item.is_public === "boolean"
  );
}

export async function listSupportedModels({ apiKey, fetchImpl = fetch }) {
  const payload = await getJson("/api/options/models", apiKey, fetchImpl);
  if (!Array.isArray(payload) || payload.some((item) => typeof item !== "string")) {
    throw new Error("Unexpected OpenHands models response.");
  }
  return payload;
}

export async function listAgents({ apiKey, fetchImpl = fetch }) {
  const payload = await getJson("/api/options/agents", apiKey, fetchImpl);
  if (!Array.isArray(payload) || payload.some((item) => typeof item !== "string")) {
    throw new Error("Unexpected OpenHands agents response.");
  }
  return payload;
}

export async function verifyAvenizeRepositoryAccess({ apiKey, fetchImpl = fetch }) {
  const repositories = await listRepositories({ apiKey, fetchImpl });
  const repository = repositories.find((item) => item.full_name.toLowerCase() === REPOSITORY);
  if (!repository) {
    throw new Error("The connected OpenHands account cannot see the required Avenize repository.");
  }
  if (repository.is_public !== false) {
    throw new Error("The Avenize repository was not reported as private; refusing the pilot.");
  }
  return Object.freeze({
    connected: true,
    repository: REPOSITORY,
    visibility: "private",
    defaultBranch: typeof repository.main_branch === "string" ? repository.main_branch : null,
    provider: "github"
  });
}
