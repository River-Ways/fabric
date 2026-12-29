"""Regression guard for approval retry-worker lock ordering.

The worker must acquire the per-event advisory lock before it obtains a row
lock. Reversing that order deadlocks against process_business_event(), which
uses advisory-lock -> row-lock ordering.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
MIGRATION = ROOT / "supabase/migrations/zzzzzzzzzz_event_bus_retry_worker_lock_order.sql"


class RetryWorkerLockOrderTests(unittest.TestCase):
    def test_retry_worker_takes_advisory_lock_before_row_lock(self):
        sql = MIGRATION.read_text(encoding="utf-8")
        match = re.search(
            r"CREATE\\s+OR\\s+REPLACE\\s+FUNCTION\\s+public\\.retry_failed_approval_events"
            r".*?AS\\s+\\$\\$(.*?)\\$\\$;",
            sql,
            flags=re.IGNORECASE | re.DOTALL,
        )
        self.assertIsNotNone(match, "retry worker definition missing")
        body = match.group(1).lower()
        advisory = body.find("pg_advisory_xact_lock")
        row_lock = body.find("for update")
        self.assertGreaterEqual(advisory, 0, "retry worker must take event advisory lock")
        self.assertGreaterEqual(row_lock, 0, "retry worker must re-lock and revalidate the row")
        self.assertLess(
            advisory,
            row_lock,
            "retry worker must acquire advisory lock before row lock to avoid inversion",
        )

    def test_retry_worker_revalidates_after_waiting_for_lock(self):
        sql = MIGRATION.read_text(encoding="utf-8").lower()
        self.assertIn("v_event.next_retry_at <= now()", sql)
        self.assertIn("v_event.dead_lettered is false", sql)
        self.assertIn("v_event.processed is true", sql)
        self.assertIn("coalesce(v_event.processing_error, '') <> ''", sql)


if __name__ == "__main__":
    unittest.main()
