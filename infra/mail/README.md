# Avenize Mail — owned infrastructure foundation

Avenize Mail is intended to become an independently operated email platform inside Avenize. Avenize owns the mail domains, servers, queues, mailbox data, policy, delivery ledger, quotas, abuse controls and customer experience. External email vendors are not the core transport.

## Current repository state

The existing product already has:
- `email_events` as the transactional delivery ledger.
- `email_contacts`, `email_templates`, `email_campaigns`, `email_sends` and sequence tables for marketing.
- `email-service` as the central transactional queue worker.
- `campaign-send` as the campaign authorization and enqueue path.
- Existing delivery reconciliation, atomic event claims, retry handling and webhook history.

The current `email-service` is coupled to Resend. This work must replace the transport behind that service without duplicating the campaign subsystem or losing historical provider IDs/events. Do not remove Resend webhook code or change production sending until a migration plan and parity tests exist.

## Selected mail server

Stalwart is the first infrastructure candidate because one self-hosted server supports SMTP, IMAP, JMAP, POP3, mailbox storage, DKIM/SPF/DMARC-related controls, queue management and administration.

- Upstream: https://github.com/stalwartlabs/stalwart
- Docker installation: https://stalw.art/docs/install/platform/docker/
- System requirements: https://stalw.art/docs/install/requirements/
- Security hardening: https://stalw.art/docs/install/security/

**Licensing and tenancy gate:** Stalwart is AGPL-3.0. Its upstream README describes multi-tenancy and several scale-oriented capabilities as Enterprise features. Do not assume the Community edition provides the isolation model Avenize needs. Before a multi-customer production launch, complete a licensing review and prove tenant isolation. Options must be evaluated explicitly: an Avenize-controlled directory/authorization layer with tested per-account boundaries, isolated instances, or a commercial licence. Never market native tenant isolation until it is independently tested.

## Local-only sandbox

This repository includes `docker-compose.local.yml`. It binds all published ports to loopback and is for developer evaluation only. It is not internet-reachable and cannot prove public inbound mail or real-world deliverability.

Set local-only secrets first (use generated high-entropy values and never commit them):
```sh
export AVENIZE_MAIL_GATEWAY_TOKEN='replace-with-random-secret'
export STALWART_SMTP_USER='restricted-submission-user'
export STALWART_SMTP_PASSWORD='local-test-password'
export STALWART_DEFAULT_FROM='notifications@avenize.test'
export AVENIZE_ALLOWED_FROM_DOMAINS='avenize.test'
docker compose -f infra/mail/docker-compose.local.yml up -d --build
docker logs avenize-mail-staging
docker logs avenize-mail-gateway
```
The gateway has no published host port; it is reachable only by services on the Compose network. Configure the Stalwart submission account through the local admin UI before testing. Configure Cloudflare Tunnel/Access separately for a remote staging environment; do not add a public Compose port. This local stack is not directly reachable by Supabase Edge Functions; a staging gateway needs a private origin and authenticated HTTPS ingress (for example Cloudflare Tunnel/Access).

The first-start wizard is at http://127.0.0.1:18080/admin. The upstream setup wizard prints a temporary bootstrap password in the container logs. Keep this port loopback-only. Complete the wizard with a non-production test domain only, then create a restricted SMTP submission identity. Persistent volumes hold configuration, mailbox data and gateway idempotency state; do not delete them to "reset" a live environment.

Stop without deleting data:
```sh
docker compose -f infra/mail/docker-compose.local.yml down
```

## Public staging is blocked until infrastructure prerequisites are confirmed

The Stalwart image's default submission listener is port 465 with implicit TLS. Port 587 is not enabled by default; only switch to 587 after adding and testing a STARTTLS listener in Stalwart. The local Compose stack maps host port 2465 to container port 465 for manual testing. <https://stalw.art/docs/server/listener/>\n\nA real internet-facing mail host needs all of the following:
- A dedicated static public IPv4 address.
- Provider-controlled PTR/reverse DNS matching the mail hostname.
- Port 25 open inbound and outbound, or an explicitly approved outbound relay strategy.
- DNS zone control for MX, SPF, DKIM and DMARC.
- TLS and a stable hostname.
- Persistent, encrypted storage and tested backups.
- Monitoring, queue visibility, bounce/complaint handling and abuse response.

Run the read-only DNS/network check after the real host and records exist:
```sh
node infra/mail/preflight.mjs --domain example.com --hostname mail.example.com --ip 203.0.113.10 --dkim-selector default
```
The example addresses are documentation placeholders. The check does not modify DNS or send email. Outbound TCP/25 is probed against a public MX host; provider/firewall inbound access still needs an external probe.

Do not point production MX records at a host until inbound and outbound delivery, TLS, SPF, DKIM, DMARC, PTR, backup/restore and abuse controls pass.

## Avenize integration target

1. Keep Supabase/Postgres as the product control plane and authoritative tenant/usage ledger.
2. A self-hosted Python standard-library gateway now lives in `infra/mail/gateway`. It authenticates requests, submits through Stalwart STARTTLS/SMTP AUTH, persists UUID idempotency keys in SQLite, returns a stable Message-ID, and quarantines ambiguous SMTP outcomes instead of blindly retrying.
3. `email-service` now has an opt-in `EMAIL_TRANSPORT=stalwart` path to the gateway. Resend remains the default until staging parity and a deliberate cutover; set `AVENIZE_MAIL_GATEWAY_URL` and `AVENIZE_MAIL_GATEWAY_TOKEN` as Edge Function secrets. The gateway must be reachable over HTTPS from the Edge Function, preferably through a Cloudflare Tunnel plus Access service authentication, while its origin listener stays private.
4. Preserve the existing atomic claim, processing recovery, campaign reconciliation and audit behavior. Do not mark a message sent merely because the gateway accepted an HTTP request; distinguish accepted/queued, delivered, bounced, complained and failed.
5. Build mailbox provisioning and inbox sync using JMAP first, with IMAP compatibility. Store only encrypted OAuth credentials for user-authorized Gmail/Microsoft imports; never collect users' mailbox passwords.
6. Use the upstream Vandelay importer or protocol APIs for mailbox migration where appropriate. Import must support preview, consent, deduplication, resumability, error reporting and deletion/export.
7. Enforce monthly usage in Postgres with atomic quota reservations, idempotency keys, tenant-scoped policies, suppression/unsubscribe lists, bounce/complaint suppression, sender verification, rate limits and an abuse kill switch.

## 3,000-email allowance

The target is up to 3,000 outbound messages per eligible user per calendar month. It is a product quota, not a claim that the service is free to operate. Do not activate or advertise this allowance until capacity, IP reputation, hosting cost, support cost and abuse controls have been measured. The quota must count accepted unique recipients, not retries; retries must reuse the original idempotency key. Transactional and marketing traffic should have distinct policy/rate limits and consent rules.

## Release gates

- [ ] Licensing and Community/Enterprise feature boundary reviewed.
- [ ] Hosting provider confirms port 25 policy and PTR control.
- [ ] Local Stalwart sandbox boots and survives restart.
- [ ] Staging public mail domain and static IP allocated.
- [ ] DNS and TLS preflight passes.
- [ ] Inbound and outbound test messages pass SPF, DKIM and DMARC.
- [ ] Gateway authentication, idempotency and replay tests pass.
- [ ] Avenize queue parity tests pass without losing current event/campaign reconciliation.
- [ ] Tenant isolation and mailbox authorization independently verified.
- [ ] Import/export, backup/restore and deletion tested.
- [ ] Abuse, unsubscribe, bounce and complaint controls verified.
- [ ] 3,000/month allowance costed and load-tested.
- [ ] Human approval before DNS cutover, production migration or deployment.

No production resources, credentials, DNS records or mail routing are changed by this foundation.
