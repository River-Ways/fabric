import { DurableObject } from "cloudflare:workers";

interface Env {
  CLAMAV: DurableObjectNamespace<ScannerContainer>;
  SCANNER_TOKEN: string;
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

    const supplied = (request.headers.get("Authorization") || "").replace(/^Bearer\\s+/i, "");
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
} satisfies ExportedHandler<Env>;
