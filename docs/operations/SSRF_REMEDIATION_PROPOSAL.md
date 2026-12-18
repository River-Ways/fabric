# SSRF remediation proposal — destination-level controls

Status: **PROPOSAL ONLY. Not implemented. No code changed.**
This is deliberately separate from the URL-scheme guard (accepted) so that a
scheme check is never mistaken for destination protection.

Governing principle: a control must constrain the network operation, not the
string that precedes it.

## Control 1 — same-origin asset fetching

Current: `url + n if n.startswith("/") else n` accepts any absolute URL.
Proposed: resolve with `urljoin(base, n)` and require `urlsplit(resolved).netloc == urlsplit(base).netloc`; otherwise skip the asset and record it.

Evidence it is safe to restrict: built assets are root-relative
(`/assets/index-*.js`, `/boot.js`), so the legitimate case never needs a
different host.

## Control 2 — reject private and reserved destinations

Current: `http://169.254.169.254/…`, `http://127.0.0.1:8080/…`, `http://10.0.0.5/`,
`http://[::1]/`, `http://localhost:5432/` are all accepted.

Proposed: resolve the host, then reject any address where
`ipaddress.ip_address(addr).is_private`, `.is_loopback`, `.is_link_local`,
`.is_reserved`, `.is_multicast` or `.is_unspecified` is true. Reject when any
resolved address is disallowed (all-addresses check, not first-address).

## Control 3 — redirects

Current: proven bypass. A URL that passes the guard redirected to a different
host and the request followed (`CROSS-HOST TARGET hit: /internal-secret`).

Proposed: either refuse redirects (`HTTPRedirectHandler` subclass returning
`None`) or re-validate `resp.geturl()` against Controls 1 and 2 before reading
the body. Refusal is simpler and this probe has no legitimate redirect need.

## Control 4 — connection-time enforcement (DNS)

Current: no pinning; the host resolves at connect time, so a rebinding answer is
invisible to any pre-flight string check.

Proposed: resolve once, validate every address, then connect to the validated
address while sending the original `Host` header (or accept the residual risk
explicitly and document it). This is the only control that binds the decision to
the connection.

## Regression test matrix (to be written with the implementation)

| # | Case | Expected |
|---|---|---|
| 1 | Relative asset `/assets/x.js` on the base host | fetched |
| 2 | Absolute same-origin `https://app.example/assets/x.js` | fetched |
| 3 | Absolute cross-host `https://evil.test/x.js` | skipped, recorded |
| 4 | IPv4 private `http://10.0.0.5/`, `http://192.168.1.1/` | refused |
| 5 | IPv4 loopback/link-local `127.0.0.1`, `169.254.169.254` | refused |
| 6 | IPv6 private/loopback `http://[::1]/`, `http://[fd00::1]/` | refused |
| 7 | Redirect 302 → `http://127.0.0.1:PORT/` | refused, not followed |
| 8 | Redirect 302 → `http://169.254.169.254/latest/meta-data/` | refused, not followed |
| 9 | Redirect 302 → same origin | followed (only if Control 3 allows same-origin redirects) |
| 10 | DNS answer changes between validation and connect | refused under Control 4 |
| 11 | Legitimate production page with `/assets/*.js` | calibration pair returned |
| 12 | Page whose only match is a fabricated `https://x.supabase.co` + `sb_publishable_…` | pair rejected unless it agrees with the configured project |

Cases 7-9 require a local HTTP server; 10 requires an injectable resolver; 11-12
require fixtures. None of these tests exist yet.

## Non-goals

- Not a general egress firewall. This hardens one operator script.
- Not a replacement for network-level egress policy in CI.
