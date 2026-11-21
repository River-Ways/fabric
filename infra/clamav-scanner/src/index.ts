import { DurableObject, WorkerEntrypoint } from "cloudflare:workers";

interface Env {
  CLAMAV: DurableObjectNamespace<ScannerContainer>;
  SCANNER_TOKEN: string;
  SUPABASE_URL: string;
  SUPABASE_SERVICE_ROLE_KEY: string;
  SCAN_UPLOADS_TRIGGER_SECRET: string;
}

function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let mismatch = 0;
  for (let i = 0; i < a.length; i++) mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return mismatch === 0;
}

const FRESHCLAM_HOST = "database.clamav.net";

export class FreshclamEgress extends WorkerEntrypoint<Env> {
  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    if (
      url.hostname !== FRESHCLAM_HOST ||
      (url.protocol !== "http:" && url.protocol !== "https:") ||
      url.username ||
      url.password ||
      url.port ||
      !["GET", "HEAD"].includes(request.method)
    ) {
      return new Response("Outbound destination denied", { status: 403 });
    }
    // Return redirects to FreshClam so any redirected host must pass the container allowlist too.
    return fetch(request, { redirect: "manual" });
  }
}

export class ScannerContainer extends DurableObject<Env> {
  private readiness: Promise<void> | null = null;

  private async ensureReady(): Promise<void> {
    if (!this.readiness) {
      this.readiness = (async () => {
        const container = this.ctx.container;
        if (!container) throw new Error("ClamAV container binding is unavailable");
        if (!container.running) {
          // FreshClam is the only runtime egress dependency. Register both
          // protocols before startup, then deny every other internet route.
          const freshclam = this.ctx.exports.FreshclamEgress;
          await container.interceptOutboundHttp(FRESHCLAM_HOST, freshclam);
          await container.interceptOutboundHttps(FRESHCLAM_HOST, freshclam);
          container.start({
            image: container.images.base,
            instance: "standard-1",
            enableInternet: false,
          });
        }
        const port = container.getTcpPort(8080);
        let lastError: unknown;
        for (let attempt = 0; attempt < 120; attempt++) {
          try {
            const response = await port.fetch("http://container/health");
            if (response.ok) return;
            lastError = new Error(`ClamAV readiness returned ${response.status}`);
          } catch (error) {
            lastError = error;
          }
          await new Promise((resolve) => setTimeout(resolve, 500));
        }
        throw new Error("ClamAV container did not become ready", { cause: lastError });
      })();
    }
    const readiness = this.readiness;
    try {
      await readiness;
    } finally {
      if (this.readiness === readiness) this.readiness = null;
    }
  }

  async fetch(request: Request): Promise<Response> {
    await this.ensureReady();
    const container = this.ctx.container;
    if (!container) throw new Error("ClamAV container binding is unavailable");
    return container.getTcpPort(8080).fetch(request);
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const isHealth = url.pathname === "/health" && request.method === "GET";
    const isScan = url.pathname === "/scan" && request.method === "POST";
    if (!isHealth && !isScan) return new Response("Not found", { status: 404 });

    const supplied = (request.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    if (!env.SCANNER_TOKEN || !supplied || !constantTimeEqual(env.SCANNER_TOKEN, supplied)) {
      return Response.json({ error: "unauthorized" }, { status: 401 });
    }

    const instance = env.CLAMAV.getByName("shared-clamav-scanner");
    if (isHealth) return instance.fetch(new Request("http://container/health"));

    const headers = new Headers(request.headers);
    headers.delete("Authorization");
    const forwarded = new Request("http://container/scan", {
      method: "POST",
      headers,
      body: request.body,
    });
    return instance.fetch(forwarded);
  },

  async scheduled(_controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    ctx.waitUntil((async () => {
      const response = await fetch(`${env.SUPABASE_URL.replace(/\/$/, "")}/functions/v1/scan-uploads`, {
        method: "POST",
        redirect: "error",
        headers: {
          "Authorization": `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
          "apikey": env.SUPABASE_SERVICE_ROLE_KEY,
          "x-avenize-scan-secret": env.SCAN_UPLOADS_TRIGGER_SECRET,
          "Content-Type": "application/json",
        },
        body: "{}",
      });
      if (!response.ok) throw new Error(`scan_dispatch_failed_${response.status}`);
    })());
  },
} satisfies ExportedHandler<Env>;
