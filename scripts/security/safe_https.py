#!/usr/bin/env python3
"""HTTPS-only client for governance probes.

The caller supplies an explicit host allowlist. This prevents dynamic probe
inputs or fetched asset URLs from selecting file-scheme URLs, cleartext HTTP, literal
IP, arbitrary ports, or an unrelated host. Redirects are not followed.
"""
from __future__ import annotations

import http.client
import ipaddress
import ssl
from dataclasses import dataclass
from urllib.parse import urlsplit, urlunsplit
from urllib.request import Request
from collections.abc import Iterable


@dataclass(frozen=True)
class SafeHTTPResponse:
    status: int
    headers: dict[str, str]
    body: bytes

    def read(self) -> bytes:
        return self.body

    def getheader(self, name: str, default: str | None = None) -> str | None:
        return self.headers.get(name.lower(), default)


def validate_https_url(url: str, allowed_hosts: Iterable[str]):
    try:
        parsed = urlsplit(url)
        port = parsed.port
    except ValueError as exc:
        raise ValueError("Malformed probe URL") from exc

    if parsed.scheme.lower() != "https" or not parsed.hostname:
        raise ValueError("Probe URL must use HTTPS and include a hostname")
    if parsed.username or parsed.password or port not in (None, 443):
        raise ValueError("Probe URL must not contain credentials or a non-default port")

    host = parsed.hostname.rstrip(".").lower()
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        raise ValueError("Literal IP addresses are not permitted for probe URLs")

    permitted = tuple(item.lstrip(".").lower() for item in allowed_hosts)
    if not any(host == item or host.endswith("." + item) for item in permitted):
        raise ValueError("Probe URL host is outside the configured allowlist")
    return parsed


def safe_https_open(
    request: Request | str,
    *,
    allowed_hosts: Iterable[str],
    timeout: int = 20,
) -> SafeHTTPResponse:
    if isinstance(request, str):
        url, method, headers, body = request, "GET", {}, None
    else:
        url = request.full_url
        method = request.get_method()
        headers = dict(request.header_items())
        body = request.data

    parsed = validate_https_url(url, allowed_hosts)
    host = parsed.hostname.rstrip(".").lower()
    path = urlunsplit(("", "", parsed.path or "/", parsed.query, ""))

    # validate_https_url enforces the host allowlist; default SSL context verifies TLS; redirects are not followed.
    # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected
    connection = http.client.HTTPSConnection(
        host,
        port=443,
        timeout=timeout,
        context=ssl.create_default_context(),
    )
    try:
        connection.request(method, path, body=body, headers=headers)
        response = connection.getresponse()
        payload = response.read()
        response_headers = {key.lower(): value for key, value in response.getheaders()}
        return SafeHTTPResponse(response.status, response_headers, payload)
    finally:
        connection.close()
