# Avenize BEAM runtime

This is an isolated Erlang/OTP service prototype for high-concurrency, ephemeral realtime session coordination.

## Implemented

- OTP application and `one_for_one` supervisor.
- Monitored session registry. Dead session processes are removed automatically.
- Explicit register, lookup, unregister and count operations.
- HTTP `/healthz` and `/readyz` endpoints for runtime health checks.
- EUnit tests for registration, duplicate protection, validation and monitor cleanup.
- Multi-stage container build; tests run during image build.

## Intended workload

Use the BEAM runtime for transient connection/session coordination, fan-out and supervised long-lived processes. Keep authoritative identity, tenant authorization, durable business events, finance, payroll and ledger writes in the existing Avenize backend (Supabase/PostgreSQL).

The registry is process-local and ephemeral. It is not a source of truth, does not persist sessions across container restarts, and must not be used to authorize access to business records. A future integration must derive tenant identity from verified server-side claims and use an explicit, authenticated Worker-to-BEAM contract.

## Deployment target

Cloudflare Containers can host the Erlang runtime beside a Worker, with the Worker as the public ingress and Durable Objects managing container lifecycle. Cloudflare documents Containers as available on the Workers Paid plan. Do not enable or upgrade a paid plan as part of this change. First confirm that the account already has the required entitlement; otherwise keep this service buildable and isolated until an approved no-cost host is available.

## Local verification

From this directory, with Erlang/OTP and rebar3 installed:

```sh
rebar3 compile
rebar3 eunit
docker build -t avenize-beam:staging .
docker run --rm -p 8080:8080 -e PORT=8080 avenize-beam:staging
curl http://localhost:8080/healthz
```

No production or staging credentials are required.
