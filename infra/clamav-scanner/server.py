#!/usr/bin/env python3
import hashlib
import json
import os
import re
import socket
import struct
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CLAMD_HOST = "127.0.0.1"
CLAMD_PORT = 3310
PORT = int(os.environ.get("PORT", "8080"))
MAX_BYTES = int(os.environ.get("MAX_SCAN_BYTES", str(200 * 1024 * 1024)))
DIGEST_RE = re.compile(r"^[0-9a-f]{64}$")


def clamd_command(command: bytes) -> str:
    with socket.create_connection((CLAMD_HOST, CLAMD_PORT), timeout=10) as sock:
        sock.sendall(command + b"\\0")
        chunks = []
        while True:
            part = sock.recv(4096)
            if not part:
                break
            chunks.append(part)
            if b"\\0" in part:
                break
        return b"".join(chunks).split(b"\\0", 1)[0].decode("utf-8", "replace")


class Handler(BaseHTTPRequestHandler):
    server_version = "AvenizeClamAV/1"

    def log_message(self, fmt, *args):
        # Never log request bodies, paths, filenames, or scanner payloads.
        print("scanner_http", self.command, self.path.split("?", 1)[0], self.log_date_time_string())

    def send_json(self, status, payload):
        body = json.dumps(payload, separators=(",", ":")).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != "/health":
            return self.send_json(404, {"error": "not_found"})
        try:
            version = clamd_command(b"zVERSION")
            return self.send_json(200, {"ok": True, "scanner_version": version})
        except OSError:
            return self.send_json(503, {"ok": False, "error": "clamd_unavailable"})

    def do_POST(self):
        if self.path != "/scan":
            return self.send_json(404, {"error": "not_found"})

        expected = (self.headers.get("X-Content-SHA256") or "").lower()
        if expected and not DIGEST_RE.fullmatch(expected):
            return self.send_json(400, {"error": "invalid_sha256"})

        try:
            remaining = int(self.headers.get("Content-Length", ""))
        except ValueError:
            return self.send_json(411, {"error": "content_length_required"})
        if remaining <= 0:
            return self.send_json(400, {"error": "empty_file"})
        if remaining > MAX_BYTES:
            return self.send_json(413, {"error": "file_too_large"})

        digest = hashlib.sha256()
        scanned_bytes = 0
        try:
            with socket.create_connection((CLAMD_HOST, CLAMD_PORT), timeout=15) as clamd:
                clamd.settimeout(180)
                clamd.sendall(b"zINSTREAM\\0")
                while remaining:
                    chunk = self.rfile.read(min(1024 * 1024, remaining))
                    if not chunk:
                        raise OSError("request_body_truncated")
                    remaining -= len(chunk)
                    scanned_bytes += len(chunk)
                    digest.update(chunk)
                    clamd.sendall(struct.pack("!I", len(chunk)))
                    clamd.sendall(chunk)
                clamd.sendall(struct.pack("!I", 0))
                response = bytearray()
                while True:
                    part = clamd.recv(4096)
                    if not part:
                        break
                    response.extend(part)
                    if b"\\0" in part:
                        break
                clamd_reply = bytes(response).split(b"\\0", 1)[0].decode("utf-8", "replace")

            actual = digest.hexdigest()
            if scanned_bytes == 0 or (expected and actual != expected):
                return self.send_json(422, {"error": "sha256_mismatch"})

            if clamd_reply.endswith(": OK"):
                verdict = "clean"
            elif " FOUND" in clamd_reply:
                verdict = "infected"
            else:
                return self.send_json(503, {"error": "clamd_scan_error"})

            version = clamd_command(b"zVERSION")
            return self.send_json(200, {
                "verdict": verdict,
                "sha256": actual,
                "scanner_version": version[:120],
            })
        except (OSError, TimeoutError):
            return self.send_json(503, {"error": "clamd_unavailable"})


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
