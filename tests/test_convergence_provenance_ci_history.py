"""The provenance gate must be able to reach the history it binds to.

THE DEFECT THIS PINS
--------------------
Issue #614 replaced the circular plan -> report -> plan fallback with a committed,
self-hashed probe artifact, and the planner now refuses to derive a plan unless the
artifact's `candidate_sha` exists in this repository's history
(`assert_candidate_in_history` -> `EXIT_ARTIFACT_STALE`).

That check is correct and fail-closed. What was missing is the CI wiring that lets it
succeed. The `convergence-plan-guards` job added the reproducibility step but left its
checkout at the default `fetch-depth: 1`. A shallow checkout contains only the tip, so
`git merge-base --is-ancestor <candidate> HEAD` cannot see the probed commit and the
gate exits 13 ("not in this repository's history") on a perfectly valid artifact.

The artifact names the commit the probe ran against, which is necessarily *older* than
the commit that commits the artifact - the same reason the binding is to history rather
than to `tree(HEAD)`. So the deeper the branch grows past the probe, the more certain a
depth-1 checkout is to fail. The gate would go red for a wiring reason while reporting a
provenance reason, which is worse than no gate: the exit code accuses the evidence.

WHY THIS IS NOT A REASON TO WEAKEN THE GATE
-------------------------------------------
The fix is to give the job the history its check requires, matching the convention
already used by every other workflow in this repository that inspects history
(`fetch-depth: 0` in mobile-native, free-security-certification, operationalization,
security-launch, wire-operational-intelligence-desks). It is NOT to relax the staleness
check or to fall back to a tree comparison that a fabricated candidate could satisfy.

These tests parse the workflow as text rather than with a YAML library: the repository
ships no YAML dependency, and the CI job runs `python3 -m unittest`, so the test must not
import one.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "schema-drift.yml"

JOB = "convergence-plan-guards"
REPRO_SCRIPT = "scripts/verify_convergence_reproducible.py"

# `git merge-base --is-ancestor` walks the commit graph, so the depth must be
# unlimited. Any finite depth is a bet that the artifact's candidate stays within
# it, and the artifact is by construction older than its own commit.
FULL_HISTORY = "fetch-depth: 0"


def job_block(text: str, job: str) -> str:
    """The lines of one job, from its `  <job>:` key to the next job key."""
    lines = text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if re.match(rf"^  {re.escape(job)}:\s*$", line):
            start = i
            break
    if start is None:
        raise AssertionError(f"job {job!r} not found in {WORKFLOW}")
    out = [lines[start]]
    for line in lines[start + 1:]:
        # A job key sits at two-space indent; a nested key is deeper.
        if re.match(r"^  \S", line) and not line.startswith("   "):
            break
        out.append(line)
    return "\n".join(out)


class ProvenanceCheckHasReachableHistory(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text()
        self.job = job_block(self.text, JOB)

    def test_job_runs_the_reproducibility_check(self) -> None:
        # If this ever stops running the check, the history assertion below would
        # guard a job that no longer performs the binding it describes.
        self.assertIn(REPRO_SCRIPT, self.job)

    def test_checkout_fetches_full_history(self) -> None:
        steps = self.job.split("\n")
        checkout = [
            i for i, line in enumerate(steps) if "actions/checkout@" in line
        ]
        self.assertTrue(checkout, f"{JOB} has no checkout step")
        # Inspect only the checkout step's own lines: up to the next `- ` step.
        start = checkout[0]
        end = next(
            (i for i in range(start + 1, len(steps)) if re.match(r"^\s*- ", steps[i])),
            len(steps),
        )
        step = "\n".join(steps[start:end])
        self.assertIn(
            FULL_HISTORY,
            step,
            f"the {JOB} checkout must set `{FULL_HISTORY}` so the provenance gate can "
            "resolve the probed candidate commit; a shallow checkout makes it exit 13 "
            "on a valid artifact",
        )


if __name__ == "__main__":
    unittest.main()
