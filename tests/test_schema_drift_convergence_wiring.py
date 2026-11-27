"""The fail-closed convergence guards must RUN in CI, not merely be path filters.

THE DEFECT THIS PINS (issue #622 / #614)
----------------------------------------
`schema-drift.yml` listed `scripts/test_convergence_guards.sh` and
`scripts/validate_convergence_plan.py` in its `paths:` filters, but no job in any
workflow ever invoked them. A path filter decides whether the workflow starts; it
does not run the script. So the fail-closed convergence path was exercised by no
gate at all and could regress while CI stayed green - a check that never runs
cannot fail, which is the "green by absence" shape issue #622 describes one level
up (a branch filter instead of a missing run step).

This test pins the wiring in `schema-drift.yml`: at least one job must actually RUN
the harness and the approved-snapshot validator, and that job must be blocking.

WHY THIS TEST PARSES THE TEXT
-----------------------------
The repository ships no YAML dependency and CI runs `python3 -m unittest`, so this
test must not import a YAML library. It reads the workflow as text, matching
`tests/test_convergence_provenance_ci_history.py`.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "schema-drift.yml"
HARNESS = "scripts/test_convergence_guards.sh"
VALIDATOR = "scripts/validate_convergence_plan.py"


def job_blocks(text):
    """Map each job name to the lines of its block (2-space-indented key)."""
    lines = text.splitlines()
    starts = [i for i, line in enumerate(lines) if re.match(r"^jobs:\s*$", line)]
    if not starts:
        raise AssertionError(f"no `jobs:` block in {WORKFLOW}")
    out = {}
    current = None
    for line in lines[starts[0] + 1:]:
        key = re.match(r"^  ([A-Za-z0-9_-]+):\s*$", line)
        if key:
            current = key.group(1)
            out[current] = []
            continue
        if current is None:
            continue
        if line and not line.startswith(" "):
            break
        out[current].append(line)
    return {name: "\n".join(body) for name, body in out.items()}


class ConvergenceGuardsRunInCI(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text()
        self.jobs = job_blocks(self.text)

    def test_harness_exists(self):
        self.assertTrue((ROOT / HARNESS).is_file(), f"{HARNESS} is missing")

    def test_a_job_runs_the_harness(self):
        runners = [n for n, body in self.jobs.items() if HARNESS in body]
        self.assertTrue(
            runners,
            f"no job in {WORKFLOW.name} runs {HARNESS}; the fail-closed "
            "convergence path is unverified in CI",
        )

    def test_a_job_runs_the_approved_snapshot_validator(self):
        runners = [n for n, body in self.jobs.items() if VALIDATOR in body]
        self.assertTrue(
            runners,
            f"no job in {WORKFLOW.name} runs {VALIDATOR}; the reviewed apply set "
            "is not pinned to the approved snapshot in CI",
        )

    def test_the_wiring_job_is_blocking(self):
        # A `continue-on-error: true` step reports success whatever the harness
        # exits with, which is the same as not running it.
        for name, body in self.jobs.items():
            if HARNESS in body or VALIDATOR in body:
                self.assertNotIn(
                    "continue-on-error: true",
                    body,
                    f"job {name!r} runs a convergence guard but is non-blocking",
                )


if __name__ == "__main__":
    unittest.main()
