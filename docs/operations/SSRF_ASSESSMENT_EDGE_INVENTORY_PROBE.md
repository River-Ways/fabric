# Destination-level SSRF assessment — `edge_inventory_probe.py`

Status: **assessment only. No behaviour changed.** This is deliberately kept out
of the URL-guard remediation, as instructed.

## Scope

`scripts/governance/edge_inventory_probe.py` → `parse_deployed(url)`:

```python
html = _safe_urlopen(url, timeout=30).read().decode()
assets = re.findall(r'src="([^"]+\.js)"', html)
for n in assets[:50]:
    data = _safe_urlopen(url + n if n.startswith("/") else n, timeout=30).read().decode()
    u = re.search(r"https://([a-z0-9]+)\.supabase\.co", data)
    k = re.search(r"sb_publishable_[A-Za-z0-9]+", data)
    if u and k:
        return (f"https://{u.group(1)}.supabase.co", k.group(0))
```

`require_http_url` enforces **scheme and host presence only**. It is not, and was
never intended to be, a destination control.

## Q1 — Is cross-host asset fetching necessary?

**No.** Built assets are root-relative:

```
dist/index.html: src="/assets/index-DKz9a1Xl.js"  href="/assets/rolldown-runtime-….js"
                 src="/boot.js"  href="/avenize-bootstrap.css"
```

The existing `url + n if n.startswith("/")` branch already covers the real
case. The `else n` branch exists only to support absolute asset URLs, which the
build does not emit. A compromised or substituted deployment could emit them,
and that is exactly the condition this probe is meant to detect.

## Q2 — Should destinations be restricted to the original host?

**Yes.** Smallest safe shape: resolve each asset with `urljoin(url, n)` and
require its host to equal the host of `url`; skip anything else. That keeps the
legitimate same-origin case and removes the cross-host branch entirely.

## Q3 — Must private and reserved addresses be rejected?

**Currently nothing rejects them.** Measured against the live guard:

| Destination | Verdict |
|---|---|
| `http://169.254.169.254/latest/meta-data/` | **allowed** |
| `http://127.0.0.1:8080/admin` | **allowed** |
| `http://10.0.0.5/` | **allowed** |
| `http://[::1]/` | **allowed** |
| `http://localhost:5432/` | **allowed** |

If a target's HTML is attacker-influenced, the probe will issue GETs from the
operator's machine or CI runner to any of those. `ipaddress.ip_address(host).is_private`
after DNS resolution would reject them, but resolution happens at connect time,
so it belongs with a resolver-pinning change, not a string check.

## Q4 — Can DNS or redirects bypass a destination restriction?

**Redirects: proven yes.** The guard is evaluated once, on the URL supplied.
`urlopen` then follows 30x without re-checking. Measured with two local servers:

```
guard verdict on the redirecting URL: http://127.0.0.1:39031/asset.js
final status: 200 | bytes: b'ok'
redirector hit: /asset.js
CROSS-HOST TARGET hit: /internal-secret   <- followed to a different host
```

A URL that passes the guard redirected to a different host and the request
followed. Any future host allowlist must therefore also either disable redirects
(`build_opener(NoRedirect)`) or re-validate `resp.geturl()` after the fact.

**DNS:** no pinning exists; the host is resolved at connect time, so a rebinding
answer is not detectable by a pre-flight string check.

## Impact, stated without inflation

- The **request** is issued to an attacker-chosen destination (side effects,
  internal-service probing, timing/error leakage).
- The response body is **not** echoed; it is only regex-scanned.
- The real consequence is **calibration spoofing**: `parse_deployed` returns the
  *first* `(supabase host, publishable key)` pair found in any asset. A
  substituted asset can supply a fabricated pair, and the verification that
  depends on it would then be reasoning about the wrong project.
- Preconditions are significant: the operator runs this against a deployment
  they chose, so the attacker must control that deployment's HTML or MITM it —
  which is the failure the probe is looking for. Treat this as defense-in-depth,
  not a remotely exploitable hole.

## Recommended follow-up (not implemented)

1. Same-origin only for assets (`urljoin` + host equality).
2. Reject private/link-local/loopback destinations after resolution.
3. Do not follow redirects, or re-validate the final URL.
4. Keep `parse_deployed` returning a pair only when host and key agree with the
   configured project — never the first pair found in arbitrary JavaScript.

Each is a behaviour change and needs its own review; none is included here.
