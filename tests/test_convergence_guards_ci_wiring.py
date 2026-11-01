"""The no-DB convergence guard harness must run in blocking CI.

THE DEFECT THIS PINS
--------------------
Issue #614 / queue rank 12. `scripts/test_convergence_guards.sh` builds disposable
fixtures with no database and no network and asserts the convergence apply path
fails closed on every failure mode: a JSON parse failure, a missing or malformed
reviewed set, duplicate or unapproved migration entries, a missing migration file,
a sha256 changed after review, a missing `SUPABASE_DB_URL`, an unconfirmable target
identity, and a missing backup acknowledgement. It is the only convergence
verification that runs without a Postgres service.

At the candidate SHA it was referenced by NO workflow, so the fail-closed path was
never exercised in CI. The workflow that carries the convergence checks lists the
harness in its `paths:` filters, so editing the harness triggered a run - but no job
ever invoked it. That is a gate that cannot fail because it never runs, the exact
shape the provenance work exists to remove.

WHY THIS TEST PARSES THE TEXT
-----------------------------
The repository ships no YAML dependency and the CI job runs `python3 -m unittest`,
so this test must not import a YAML library. It reads the workflow as text,
matching `tests/test_convergence_provenance_ci_history.py`.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "ci.yml"
HARNESS = ROOT / "scripts" / "test_convergence_guards.sh"
HARNESS_REF = "scripts/test_convergence_guards.sh"


def job_blocks(text: str) -> dict[str, str]:
    """Map each job name to the lines of its block (2-space-indented key)."""
    lines = text.splitlines()
    starts = [
        i for i, line in enumerate(lines) if re.match(r"^jobs:\s*$", line)
    ]
    if not starts:
        raise AssertionError(f"no `jobs:` block in {WORKFLOW}")
    out: dict[str, list[str]] = {}
    current: str | None = None
    for line in lines[starts[0] + 1:]:
        key = re.match(r"^  ([A-Za-z0-9_-]+):\s*$", line)
        if key:
            current = key.group(1)
            out[current] = []
            continue
        if current is None:
            continue
        # A non-blank line at column 0 ends the jobs block.
        if line and not line.startswith(" "):
            break
        out[current].append(line)
    return {name: "\n".join(body) for name, body in out.items()}


class ConvergenceGuardsRunInCI(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text()
        self.jobs = job_blocks(self.text)

    def test_harness_exists(self) -> None:
        self.assertTrue(HARNESS.is_file(), f"{HARNESS_REF} is missing")

    def test_a_job_runs_the_harness(self) -> None:
        runners = [name for name, body in self.jobs.items() if HARNESS_REF in body]
        self.assertTrue(
            runners,
            f"no job in {WORKFLOW.name} runs {HARNESS_REF}; the fail-closed "
            "convergence path is unverified in CI",
        )

    def test_harness_job_is_blocking(self) -> None:
        # A `continue-on-error: true` step reports success whatever the harness
        # exits with, which is the same as not running it.
        for name, body in self.jobs.items():
            if HARNESS_REF in body:
                self.assertNotIn(
                    "continue-on-error: true",
                    body,
                    f"job {name!r} runs {HARNESS_REF} but is non-blocking",
                )

    def test_workflow_runs_on_pull_requests_to_main(self) -> None:
        # A release-branch-only trigger would leave the gate green by absence on
        # the PRs that change the files it guards (the #622 failure mode).
        match = re.search(r"^  pull_request:\s*$", self.text, re.M)
        self.assertIsNotNone(
            match, f"{WORKFLOW.name} has no pull_request trigger"
        )
        tail = self.text[match.end():]
        stop = re.search(r"^  \S", tail, re.M)
        block = tail[: stop.start()] if stop else tail
        self.assertTrue(
            "main" in block or "branches" not in block,
            "the pull_request trigger must include `main` (or set no branch "
            "filter) so the harness runs on PRs to main",
        )


if __name__ == "__main__":
    unittest.main()
