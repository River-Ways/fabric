# Avenize Mail SMTP gateway

Small, dependency-free HTTP-to-SMTP bridge. It is intended to run on the same private network as Stalwart, not on the public internet.

## Required environment

- \`AVENIZE_MAIL_GATEWAY_TOKEN\`: high-entropy secret shared only with the calling Edge Function.
- \`STALWART_SMTP_HOST\`: Stalwart private service hostname.
- \`STALWART_SMTP_PORT\`: 587 (STARTTLS) or 465 (implicit TLS).
- \`STALWART_SMTP_USER\` and \`STALWART_SMTP_PASSWORD\`: restricted submission identity.
- \`STALWART_DEFAULT_FROM\`: verified sender address.
- \`AVENIZE_ALLOWED_FROM_DOMAINS\`: comma-separated verified sender domains.
- \`GATEWAY_DB_PATH\`: persistent SQLite path.

## API

POST \`/v1/send\`, bearer authentication, and a UUID \`Idempotency-Key\` header. Body: \`from\`, \`to\` (exactly one address per message), \`subject\`, \`text\`, and \`html\`.

Authenticated GET `\\`/v1/status/{idempotency-key}\\`` returns only the submission state and stable Message-ID. Use it to reconcile a gateway request that remained `\\`processing\\`` or became `\\`uncertain\\``; compare the Message-ID with Stalwart's queue/logs before any operator-authorized recovery.

A 202 response means Stalwart accepted the SMTP transaction; it does not mean the recipient's mailbox accepted final delivery. A replay of an accepted key returns the same stable Message-ID. A key reused with a different payload returns 409. A request whose SMTP outcome became ambiguous is marked \`uncertain\` and cannot be automatically retried; reconcile it against Stalwart's queue/logs before operator-authorized recovery.

The gateway validates sender domains, bounds request size, uses TLS and optional SMTP AUTH, persists idempotency before SMTP submission, and does not log message contents or authorization headers. `AVENIZE_ALLOWED_FROM_DOMAINS` must include the platform sender domain and every business domain already marked verified in Avenize; a newly verified business domain cannot send until this allowlist is synchronized. Automating that domain-sync lifecycle is a remaining integration task. Keep the HTTP listener private and rotate the shared token if exposed.

## Important limitation

SMTP does not provide universal end-to-end exactly-once delivery. The durable idempotency ledger prevents routine duplicate submissions, while ambiguous network failures are quarantined rather than retried blindly. Delivery/bounce/complaint state must be reconciled separately from SMTP acceptance.
