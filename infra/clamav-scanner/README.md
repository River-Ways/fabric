# Avenize ClamAV scanner (Cloudflare Container)

This is the isolated runtime that the Supabase `scan-uploads` Edge Function calls.
It is intentionally separate from the main `fabric` Worker and does not change
the existing `wrangler.jsonc`, app deployment, or production resources.

## Contract

- `POST /scan`: raw file bytes; requires a Bearer token at the Worker boundary.
  The container computes SHA-256 while streaming into ClamAV. An optional
  `X-Content-SHA256` header, when supplied, is verified. Returns
  `{ verdict: "clean" | "infected", sha256, scanner_version }`.
- `GET /health`: readiness and ClamAV version only.
- The container recomputes SHA-256 while streaming the object into ClamAV's
  `INSTREAM` protocol. A mismatch never returns a clean verdict.
- Request bodies, filenames, storage paths, and secrets are never logged.
- Signature updates are required at startup and refreshed every four hours.
  If fresh signatures cannot be loaded at startup, the container does not become
  healthy. Internet egress is enabled only because ClamAV must fetch signature databases.

## Provisioning (not performed)

Cloudflare Containers require an eligible Workers plan and metered resources.
Confirm current plan eligibility, instance sizing, and pricing before deployment.
No billing, account settings, secrets, Durable Object namespaces, or live
resources have been changed by this code-only candidate.

When explicitly approved:

1. From this directory, build/deploy with the repository's pinned Wrangler version.
2. Set the Worker secret `SCANNER_TOKEN` using Wrangler secrets; do not put it
   in this file or in source control.
3. Configure Supabase Edge Function secrets:
   - `CLAMAV_SCANNER_URL=https://<worker-host>/scan`
   - `CLAMAV_SCANNER_TOKEN=<same secret value>`
   - `CLAMAV_MAX_FILE_BYTES=209715200`
   - `SCAN_UPLOADS_TRIGGER_SECRET=<separate random trigger secret>`
4. Invoke `scan-uploads` from a secured scheduler or queue consumer with both
   `Authorization: Bearer <Supabase service-role JWT>` (the default Edge
   gateway JWT check) and `x-avenize-scan-secret`. Do not expose either secret
   to browsers.
5. Verify health, clean EICAR test-file rejection, known-clean sample handling,
   digest mismatch, timeout, retry, and concurrent-claim behavior before
   enabling business uploads.

## Runtime notes

- The default scanner cap is 200 MiB; uploads larger than this remain
  quarantined with a retryable scanner error until the configured capacity is
  increased and tested.
- ClamAV definitions must be fresh. A container that cannot initialize
  signatures does not become healthy.
- Uploaded objects are immutable after first write, so the bytes read for a scan
are the bytes that will later be served. The Edge Function streams the Blob to
the scanner and records the scanner-computed digest; it does not buffer the
entire file in memory.

This is an initial single-instance scanner. Scale only after measuring
  memory, throughput, and cold-start behavior; do not assume that increasing
  instance count is safe for this stateful clamd process.
