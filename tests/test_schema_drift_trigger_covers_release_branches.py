"""The contract gate must run on the branches the release actually integrates through.

THE DEFECT THIS PINS (issue #622)
---------------------------------
`schema-drift.yml` carries the `convergence-plan-guards` job, which runs
`verify_convergence_reproducible.py` and `test_convergence_provenance_controls.py`.
Its `pull_request` trigger was `branches: [main]` only.

The pre-ads work does not integrate through `main`:

    fix/*  ->  release/pre-ads-combined  ->  reconcile/pre-ads-final-certification  ->  main

Neither certification branch is an ancestor of `main`, so a PR based on either
one does not match `branches: [main]` and **no job in the workflow runs**. PR #617
carried the P0 provenance fix and reported `check-runs total_count = 0`.

That is worse than a missing gate. A registered check that never executes cannot
fail, so it reads as green while proving nothing - the same "evidence that proves
nothing" failure the provenance work existed to remove.

WHY A TEST
----------
The trigger is not a file the gate reads; it is the thing that decides whether the
gate runs at all. Nothing else in the suite can catch its removal, because a
workflow that does not run executes no tests.

These tests parse the workflow as text, matching
`tests/test_convergence_provenance_ci_history.py`: the repository ships no YAML
dependency and CI runs `python3 -m unittest`, so no YAML library may be imported.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "schema-drift.yml"

# The branches the pre-ads certification work integrates through.
REQUIRED_BRANCHES = (
    "release/pre-ads-combined",
    "reconcile/pre-ads-final-certification",
)

GUARDS_JOB = "convergence-plan-guards"


def trigger_block(text: str, event: str) -> str:
    """The lines under `on.<event>:`, up to the next sibling event key.

    Scoped to the `on:` mapping so a `branches:` key belonging to some other
    top-level mapping (a job, a step) can never satisfy the assertions.
    """
    lines = text.splitlines()
    on_index = next(
        (i for i, line in enumerate(lines) if re.match(r"^on:\s*$", line)), None
    )
    if on_index is None:
        raise AssertionError(f"{WORKFLOW} has no top-level `on:` mapping")

    start = None
    for i in range(on_index + 1, len(lines)):
        line = lines[i]
        if re.match(r"^\S", line):  # a new top-level key ends the `on:` mapping
            break
        if re.match(rf"^  {re.escape(event)}:\s*$", line):
            start = i
            break
    if start is None:
        raise AssertionError(f"{WORKFLOW} does not declare `on.{event}`")

    out = [lines[start]]
    for line in lines[start + 1:]:
        if re.match(r"^\S", line):
            break
        if re.match(r"^  \S", line):  # a sibling event key under `on:`
            break
        out.append(line)
    return "\n".join(out)


def branch_entries(block: str) -> list[str]:
    """Branch names from either the inline `[a, b]` or the block-list form."""
    inline = re.search(r"^ {4}branches:\s*\[(.*?)\]\s*$", block, re.MULTILINE)
    if inline:
        return [b.strip().strip("'\"") for b in inline.group(1).split(",") if b.strip()]
    listed = re.search(
        r"^ {4}branches:\s*\n((?: {6}-\s*\S.*\n?)+)", block, re.MULTILINE
    )
    if not listed:
        return []
    return [
        m.group(1).strip().strip("'\"")
        for m in re.finditer(r"-\s*(\S.*)", listed.group(1))
    ]


class PullRequestTriggerCoversReleaseBranches(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text()
        self.block = trigger_block(self.text, "pull_request")

    def test_main_is_still_covered(self) -> None:
        # Widening the trigger must not lose the branch the gate originally
        # protected.
        self.assertIn("main", branch_entries(self.block))

    def test_release_branches_are_covered(self) -> None:
        branches = branch_entries(self.block)
        for branch in REQUIRED_BRANCHES:
            self.assertIn(
                branch,
                branches,
                f"`on.pull_request.branches` must list {branch!r}: PRs targeting it "
                "do not match `branches: [main]`, so no job in this workflow runs "
                "and the convergence gate is green by absence (issue #622)",
            )

    def test_paths_filter_still_present(self) -> None:
        # The branch list was the defect; the path filter is what keeps this
        # 20-job workflow off unrelated PRs. Losing it would run the whole
        # workflow on every release-branch PR, which is the cost the
        # narrow-branch decision was meant to avoid.
        self.assertIn(
            "paths:",
            self.block,
            "the pull_request trigger must keep its `paths:` filter; the branch "
            "list is widened deliberately, the workflow is not meant to run on "
            "every release-branch PR",
        )


class GuardsJobIsStillPresent(unittest.TestCase):
    """A trigger fix is worthless if the gate it exposes no longer exists."""

    def test_guards_job_present(self) -> None:
        self.assertIn(f"  {GUARDS_JOB}:", WORKFLOW.read_text())

    def test_guards_job_runs_the_convergence_guards(self) -> None:
        text = WORKFLOW.read_text()
        block = text[text.index(f"  {GUARDS_JOB}:"):]
        self.assertIn(
            "scripts/test_convergence_guards.sh",
            block,
            f"the {GUARDS_JOB} job must still run the fail-closed convergence "
            "guards; a trigger that exposes an empty job gates nothing",
        )

    def test_reproducibility_step_wiring_is_tracked(self) -> None:
        """The trigger fix alone does not put the provenance checks in CI.

        On this base the guards job runs only `test_convergence_guards.sh`. The
        reproducibility step and the adversarial controls are added by PR #617
        (`fix/issue-614-convergence-provenance`). Widening the trigger exposes
        whatever the job contains on the branch the PR merges into, so the
        provenance gate only reaches CI once both land. This test records that
        dependency rather than asserting a state this branch does not have.
        """
        text = WORKFLOW.read_text()
        block = text[text.index(f"  {GUARDS_JOB}:"):]
        has_repro = "scripts/verify_convergence_reproducible.py" in block
        has_controls = "scripts/test_convergence_provenance_controls.py" in block
        if has_repro or has_controls:
            # PR #617 has landed here: both must be wired, not just one.
            self.assertTrue(
                has_repro and has_controls,
                "the guards job runs one provenance check but not the other; the "
                "reproducibility step and the adversarial controls are a pair",
            )


if __name__ == "__main__":
    unittest.main()
