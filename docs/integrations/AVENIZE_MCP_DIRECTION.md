# Avenize MCP Direction — Closed

Effective: 2026-09-18
Status: Adopted implementation contract

## Decision

Avenize uses MCP as an operator/build/QA integration layer, not as a hidden runtime dependency.

The product remains Avenize-native first:

Avenize data → governed application services → MCP operator tools

An MCP can inspect, test, document, or operate a bounded capability. It must not become a second business-logic layer or bypass Avenize authorization.

## Canonical MCP surface

| MCP | Responsibility | Boundary |
|---|---|---|
| GitHub | source, PRs, issues, commits | build |
| Supabase | schema, migrations, RLS, functions, logs | build / operate |
| Cloudflare | DNS, Workers, R2, production delivery | operate |
| Vercel | preview, QA and deployment inspection | build / QA only |
| Playwright | browser journeys and UI verification | QA |
| agent-browser | interactive browser verification | QA |
| Context7 | current framework/library documentation | build |
| Figma | approved design reference | design |
| Canva | approved marketing asset workflow | marketing |
| Paystack | payment integration inspection | payments |
| Paddle | international billing integration inspection | payments |

Machine-readable registry: config/mcp.registry.json

## Security contract

1. MCP access never becomes an authorization boundary.
2. Runtime authorization remains Supabase RLS and server-side policy.
3. Model context never receives a Supabase service-role credential.
4. Production writes are bounded, auditable, and idempotent.
5. External MCP failure must not make core Avenize functionality unavailable.
6. Vercel remains a QA/preview tool on the Cloudflare-controlled production path.
7. Provider-specific MCPs are replaceable; Avenize business contracts remain canonical.

## Closeout test

The MCP matter is considered closed when a tool can be mapped to one of the registry responsibilities above and its action remains inside the stated boundary. No additional MCP provider is required for the Avenize product to function.

This prevents MCP accumulation from becoming another technology stack while still giving the team a standard operator surface for build, design, QA, payments, and production operations.