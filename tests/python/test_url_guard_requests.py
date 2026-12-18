"""Guard normalization tests: string input, Request input, call-site coverage,
negative control, and request-property preservation.

Run with:  python3 -m unittest discover -s tests/python -v
"""
import ast
import importlib.util
import sys
import threading
import unittest
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts" / "lib"))

from safe_url import require_http_url  # noqa: E402

GUARDED_MODULES = [
    "scripts/governance/production_certification.py",
    "scripts/governance/retrieve_security_findings.py",
    "scripts/governance/edge_inventory_probe.py",
    "scripts/probe_rpc_presence.py",
    "scripts/verify_production_contract.py",
    "scripts/verify_production_columns.py",
]


def load_guard(rel_path):
    """Import a script and return its _safe_urlopen, tolerating argv/env exits."""
    path = ROOT / rel_path
    name = "guard_" + path.stem
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    old_argv = sys.argv
    sys.argv = [str(path)]
    try:
        spec.loader.exec_module(mod)
    except SystemExit:
        pass
    finally:
        sys.argv = old_argv
    return getattr(mod, "_safe_urlopen", None)


class Case1StringInput(unittest.TestCase):
    def test_plain_string_is_recognized(self):
        self.assertEqual(require_http_url("https://x.test/a"), "https://x.test/a")

    def test_string_rejection_names_the_scheme(self):
        with self.assertRaises(ValueError) as ctx:
            require_http_url("file:///etc/passwd")
        self.assertIn("file", str(ctx.exception))


class Case2RequestInput(unittest.TestCase):
    def test_request_exposes_full_url_as_a_string(self):
        req = urllib.request.Request("https://x.test/a?b=1")
        self.assertIsInstance(req.full_url, str)
        self.assertEqual(req.full_url, "https://x.test/a?b=1")

    def test_guard_reads_full_url_attribute(self):
        import inspect
        for rel in GUARDED_MODULES:
            guard = load_guard(rel)
            self.assertIsNotNone(guard, f"no _safe_urlopen in {rel}")
            with self.subTest(module=rel):
                self.assertIn("full_url", inspect.getsource(guard))

    def test_bad_request_is_judged_by_its_real_url(self):
        # If the guard evaluated str(request) instead of request.full_url, the
        # message would not contain the scheme. This is the normalization proof.
        for rel in GUARDED_MODULES:
            guard = load_guard(rel)
            with self.subTest(module=rel):
                with self.assertRaises(ValueError) as ctx:
                    guard(urllib.request.Request("file:///etc/passwd"))
                self.assertIn("file", str(ctx.exception))
                self.assertNotIn("Request", str(ctx.exception))


class Case3CallSiteCoverage(unittest.TestCase):
    """Every urlopen call in scripts/ must be lexically inside _safe_urlopen."""

    def test_no_unguarded_urlopen_call(self):
        offenders = []
        for path in sorted((ROOT / "scripts").rglob("*.py")):
            tree = ast.parse(path.read_text())
            stack = []

            class V(ast.NodeVisitor):
                def visit_FunctionDef(self, node):
                    stack.append(node.name)
                    self.generic_visit(node)
                    stack.pop()

                visit_AsyncFunctionDef = visit_FunctionDef

                def visit_Call(self, node):
                    fn = node.func
                    name = fn.attr if isinstance(fn, ast.Attribute) else getattr(fn, "id", None)
                    if name == "urlopen" and (not stack or stack[-1] != "_safe_urlopen"):
                        offenders.append(f"{path.relative_to(ROOT)}:{node.lineno} enclosing={stack[-1] if stack else None}")
                    self.generic_visit(node)

            V().visit(tree)
        self.assertEqual(offenders, [], f"unguarded urlopen call sites: {offenders}")

    def test_expected_number_of_call_sites(self):
        sites = []
        for path in sorted((ROOT / "scripts").rglob("*.py")):
            for i, line in enumerate(path.read_text().split("\n"), 1):
                if "_safe_urlopen(" in line and "def _safe_urlopen" not in line:
                    sites.append((str(path.relative_to(ROOT)), i))
        # 10 call sites today (7 pass Request, 3 pass str). Recorded so a new
        # caller cannot be added without this count being updated deliberately.
        self.assertEqual(len(sites), 10, f"call sites changed: {sites}")


class Case4NegativeControlWithRequest(unittest.TestCase):
    def test_file_request_blocked_in_every_module(self):
        for rel in GUARDED_MODULES:
            guard = load_guard(rel)
            with self.subTest(module=rel):
                with self.assertRaises(ValueError):
                    guard(urllib.request.Request("file:///etc/passwd"))

    def test_ftp_request_blocked_in_every_module(self):
        for rel in GUARDED_MODULES:
            guard = load_guard(rel)
            with self.subTest(module=rel):
                with self.assertRaises(ValueError):
                    guard(urllib.request.Request("ftp://x.test/f"))

    def test_hostless_request_blocked(self):
        for rel in GUARDED_MODULES:
            guard = load_guard(rel)
            with self.subTest(module=rel):
                with self.assertRaises(ValueError):
                    guard(urllib.request.Request("http:///nohost"))


class Case5PropertyPreservation(unittest.TestCase):
    def test_method_headers_and_body_reach_the_server(self):
        seen = {}

        class H(BaseHTTPRequestHandler):
            def do_POST(self):
                length = int(self.headers.get("Content-Length", 0))
                seen["method"] = self.command
                seen["header"] = self.headers.get("X-Avenize-Test")
                seen["body"] = self.rfile.read(length).decode()
                self.send_response(200)
                self.send_header("Content-Length", "2")
                self.end_headers()
                self.wfile.write(b"ok")

            def log_message(self, *a):
                pass

        srv = HTTPServer(("127.0.0.1", 0), H)
        t = threading.Thread(target=srv.handle_request, daemon=True)
        t.start()
        try:
            guard = load_guard("scripts/verify_production_contract.py")
            req = urllib.request.Request(
                f"http://127.0.0.1:{srv.server_port}/probe",
                data=b'{"ping":true}',
                headers={"X-Avenize-Test": "kept", "Content-Type": "application/json"},
                method="POST",
            )
            with guard(req, timeout=10) as resp:
                self.assertEqual(resp.status, 200)
            t.join(5)
        finally:
            srv.server_close()
        self.assertEqual(seen.get("method"), "POST")
        self.assertEqual(seen.get("header"), "kept")
        self.assertEqual(seen.get("body"), '{"ping":true}')


if __name__ == "__main__":
    unittest.main()
