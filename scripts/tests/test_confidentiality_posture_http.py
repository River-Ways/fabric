#!/usr/bin/env python3
"""Prove verify_confidentiality_posture.py discriminates PASS/FAIL/WARN over HTTP.

Stands up a tiny PostgREST-shaped server that returns a canned response for
/rpc/confidentiality_posture, then runs the real script against it with a
service-role key set, and asserts the exit code + printed verdict. This is the
end-to-end proof that the production check is wired correctly, independent of
any real Supabase.

    python3 scripts/tests/test_confidentiality_posture_http.py
"""
from __future__ import annotations

import http.server
import json
import os
import subprocess
import sys
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SCRIPT = ROOT / "scripts" / "verify_confidentiality_posture.py"

# (name, canned body, http status, expected exit, expected verdict text)
CASES = [
    ("clean posture", json.dumps({"passed": True, "checked_tables": ["copilot_messages"], "violations": []}), 200, 0, "PASS"),
    ("relaxed policy", json.dumps({"passed": False, "violations": ["copilot_messages: 1 business-wide SELECT policy"]}), 200, 1, "FAIL"),
    ("scalar wrapped in array", json.dumps([{"passed": True, "checked_tables": ["notifications"], "violations": []}]), 200, 0, "PASS"),
    ("rpc not applied", json.dumps({"message": "Could not find the function public.confidentiality_posture in the schema cache"}), 404, 2, "WARN"),
    ("permission denied", json.dumps({"message": "permission denied"}), 401, 2, "WARN"),
]


class Handler(http.server.BaseHTTPRequestHandler):
    body = b"{}"
    status = 200

    def do_POST(self):  # noqa: N802
        self.send_response(self.status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(self.body)))
        self.end_headers()
        self.wfile.write(self.body)

    def log_message(self, *a):  # silence
        pass


def main() -> int:
    srv = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()

    failures = 0
    for name, body, status, want_exit, want_verdict in CASES:
        Handler.body, Handler.status = body.encode(), status
        env = dict(os.environ)
        env["SUPABASE_URL"] = f"http://127.0.0.1:{port}"
        env["SUPABASE_SERVICE_ROLE_KEY"] = "test-service-key"
        proc = subprocess.run([sys.executable, str(SCRIPT)], capture_output=True, text=True, env=env)
        ok = proc.returncode == want_exit and want_verdict in proc.stdout
        first = proc.stdout.splitlines()[0] if proc.stdout else "<none>"
        print(f"{'ok  ' if ok else 'FAIL'} {name}: exit={proc.returncode} (want {want_exit}), {first}")
        if not ok:
            failures += 1
            print(f"     stdout: {proc.stdout.strip()}")

    srv.shutdown()
    print(f"\n{'ALL PASS' if failures == 0 else f'{failures} FAILED'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
