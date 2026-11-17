import { DurableObject } from "cloudflare:workers";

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

export class ScannerContainer extends DurableObject<Env> {
  async fetch(request: Request): Promise<Response> {
    const port = this.ctx.container.getTcpPort(8080);
    if (!this.ctx.container.running) {
      this.ctx.container.start({
        image: this.ctx.container.images.base,
        enableInternet: true,
      });
    }
    return port.fetch(request);
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health" && request.method === "GET") {
      const instance = env.CLAMAV.getByName("shared-clamav-scanner");
      return instance.fetch(new Request("http://container/health"));
    }
    if (url.pathname !== "/scan" || request.method !== "POST") {
      return new Response("Not found", { status: 404 });
    }

    const supplied = (request.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    if (!env.SCANNER_TOKEN || !supplied || !constantTimeEqual(env.SCANNER_TOKEN, supplied)) {
      return Response.json({ error: "unauthorized" }, { status: 401 });
    }

    const headers = new Headers(request.headers);
    headers.delete("Authorization");
    const forwarded = new Request("http://container/scan", {
      method: "POST",
      headers,
      body: request.body,
    });
    const instance = env.CLAMAV.getByName("shared-clamav-scanner");
    return instance.fetch(forwarded);
  },

  async scheduled(_controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    ctx.waitUntil((async () => {
      const response = await fetch(`${env.SUPABASE_URL.replace(/\\/$/, "")}/functions/v1/scan-uploads`, {
        method: "POST",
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
