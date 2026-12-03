from __future__ import annotations

import sys
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from scripts import preflight_support_live


class SupportPreflightCredentialTests(unittest.TestCase):
    def test_parses_postgres_uri_into_libpq_environment(self) -> None:
        url = (
            "postgresql://operator%40avenize:p%40ss%3Aword@db.example.test:6543/"
            "postgres?sslmode=require&connect_timeout=7&application_name=avenize%20preflight"
        )
        env = preflight_support_live.build_psql_env(url)

        self.assertEqual(env["PGHOST"], "db.example.test")
        self.assertEqual(env["PGPORT"], "6543")
        self.assertEqual(env["PGDATABASE"], "postgres")
        self.assertEqual(env["PGUSER"], "operator@avenize")
        self.assertEqual(env["PGPASSWORD"], "p@ss:word")
        self.assertEqual(env["PGSSLMODE"], "require")
        self.assertEqual(env["PGCONNECT_TIMEOUT"], "7")
        self.assertEqual(env["PGAPPNAME"], "avenize preflight")

    def test_password_never_enters_psql_argv(self) -> None:
        url = "postgresql://operator:secret-value@db.example.test/postgres?sslmode=require"
        completed = SimpleNamespace(returncode=0, stdout="1\n", stderr="")

        with (
            patch.object(preflight_support_live, "URL", url),
            patch.object(preflight_support_live.subprocess, "run", return_value=completed) as run,
        ):
            preflight_support_live.run("SELECT 1;")

        argv = run.call_args.args[0]
        child_env = run.call_args.kwargs["env"]
        self.assertNotIn(url, argv)
        self.assertNotIn("secret-value", " ".join(argv))
        self.assertEqual(child_env["PGPASSWORD"], "secret-value")

    def test_rejects_non_postgres_urls(self) -> None:
        with self.assertRaises(ValueError):
            preflight_support_live.build_psql_env("https://example.test/db")


if __name__ == "__main__":
    unittest.main()
