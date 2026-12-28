"""The convergence guards must actually run where the convergence files change.

THE DEFECT THIS PINS
--------------------
Issue #622. `.github/workflows/schema-drift.yml` holds the `convergence-plan-guards`
job, which runs the reproducibility check and the adversarial controls. Its
`pull_request` trigger was `branches: [main]`.

The convergence plan and its approval are edited on the pre-ads release branches:
PR #617 (and the release PRs around it) target `release/pre-ads-combined` or
`reconcile/pre-ads-final-certification`. A `branches: [main]` filter does not match a
PR whose *base* is a release branch, so none of the job's steps run on the PRs that
change the very files it verifies.

Worse, and confirmed empirically rather than by reading the filter alone: the job does
not exist on `main` at all. It was added on the release branch. So `branches: [main]`
meant the gate could only fire in the one repository state that does not contain it.
The gate was green by absence - a check that never runs cannot fail, and it certifies
nothing. That is the exact failure mode the provenance work exists to remove.

A second, narrower instance of the same shape was found while verifying this: the
`paths:` filter did not list the guard scripts themselves
(`verify_convergence_reproducible.py`, `test_convergence_provenance_controls.py`,
`provenance_artifacts.py`, ...). Editing a guard did not run the guard.

WHY THESE TESTS PARSE THE TEXT
------------------------------
The repository ships no YAML dependency and the CI job runs `python3 -m unittest`, so
these tests must not import a YAML library. They read the workflow as text and assert
on the trigger block, matching the convention in
`tests/test_convergence_provenance_ci_history.py`.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "schema-drift.yml"

# The release integration branches. A PR targeting any of these must run the gates.
#
# Exact names, not globs, to match the canonical #622 fix (#624). Two divergent
# fixes for the same defect must not both land: whichever hunk wins on merge
# would leave the other test describing a form the file no longer has.
RELEASE_BRANCHES = ("release/pre-ads-combined", "reconcile/pre-ads-final-certification")

# Scripts the convergence-plan-guards job runs. Editing one must trigger the
# workflow, or the edit is unverified.
GUARD_SCRIPTS = (
    "scripts/verify_convergence_reproducible.py",
    "scripts/test_convergence_provenance_controls.py",
    "scripts/provenance_artifacts.py",
    "scripts/capture_probe_artifact.py",
    "scripts/test_convergence_guards.sh",
    "scripts/check_reviewed_set_table_coverage.py",
)

# Helpers the guard scripts source or import. They are guards too: `hermetic_env.sh`
# is what stops the suite from reaching a live database, so weakening it must run
# the suite it protects. Derived from the guard sources rather than hard-coded.
HELPER_REFERENCE = re.compile(r"scripts/lib/[\w.-]+")


def guard_helpers() -> set[str]:
    return {
        ref.group(0)
        for script in GUARD_SCRIPTS
        for ref in HELPER_REFERENCE.finditer((ROOT / script).read_text())
    }


def trigger_block(text: str, event: str) -> str:
    """The indented block under a top-level trigger (`pull_request:`, `push:`).

    Scoped to the `on:` mapping so a `paths:` inside a step cannot be mistaken
    for the trigger's own list.
    """
    on_at = re.search(r"^on:\s*$", text, re.M)
    if not on_at:
        raise AssertionError("no top-level `on:` mapping")
    body = text[on_at.end():]
    m = re.search(rf"^  {event}:\s*$(?P<block>(?:\n(?:    .*)?)*)", body, re.M)
    if not m:
        raise AssertionError(f"no `{event}:` trigger")
    return m.group("block")


def listed_under(block: str, key: str) -> list[str]:
    """Entries of a YAML list scalar (`branches: [a, b]` or a `- x` sequence).

    Comment lines are permitted inside the sequence and skipped: a list may be
    annotated, and a parser that stops at the first `#` would silently verify
    only the entries above it - the same green-by-absence shape the tests exist
    to catch.
    """
    inline = re.search(rf"^\s+{key}:\s*\[([^\]]*)\]", block, re.M)
    if inline:
        return [x.strip().strip("'\"") for x in inline.group(1).split(",") if x.strip()]
    seq = re.search(
        rf"^\s+{key}:\s*\n(?P<items>(?:(?:^\s+-\s*.+|^\s*#.*)\n?)*)", block, re.M
    )
    if not seq:
        return []
    return [
        m.group(1).strip().strip("'\"")
        for m in re.finditer(r"^\s+-\s*(.+)$", seq.group("items"), re.M)
    ]


class GuardsRunWhereTheFilesChange(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text()

    def test_pull_request_covers_the_release_branches(self):
        branches = listed_under(trigger_block(self.text, "pull_request"), "branches")
        self.assertIn("main", branches)
        for branch in RELEASE_BRANCHES:
            self.assertIn(
                branch,
                branches,
                f"a PR into {branch} changes the convergence files but does not "
                f"trigger this workflow, so the guards never run on it (#622)",
            )

    def test_push_keeps_the_post_merge_gate(self):
        """`push` is deliberately NOT widened - the PR trigger is the gate.

        Widening `push` too would run the whole workflow a second time for one
        release-branch change and would diverge from the canonical #622 fix.
        What must hold is that `main` keeps its post-merge gate.
        """
        branches = listed_under(trigger_block(self.text, "push"), "branches")
        self.assertIn("main", branches)

    def test_pull_request_paths_include_the_guard_scripts(self):
        paths = listed_under(trigger_block(self.text, "pull_request"), "paths")
        for script in GUARD_SCRIPTS:
            self.assertIn(
                script,
                paths,
                f"editing {script} would not run the guard it belongs to",
            )

    def test_paths_lists_hold_no_branch_globs(self):
        """`paths:` and `branches:` are different filters; mixing them is a bug."""
        for event in ("pull_request", "push"):
            paths = listed_under(trigger_block(self.text, event), "paths")
            leaked = [p for p in paths if p.startswith(("release/", "reconcile/"))]
            self.assertEqual(
                leaked, [], f"{event}.paths contains branch globs: {leaked}"
            )

    def test_paths_cover_the_helpers_the_guards_source(self):
        """Editing a helper the guards source must run the guards.

        One level below `test_pull_request_paths_include_the_guard_scripts`: a
        filter that names the guard but not the file it sources leaves the edit
        unverified — the green-by-absence shape this class exists to catch.
        """
        helpers = guard_helpers()
        self.assertTrue(helpers, "no sourced helper found; guard layout changed")
        for event in ("pull_request", "push"):
            paths = listed_under(trigger_block(self.text, event), "paths")
            for helper in sorted(helpers):
                covered = any(
                    p == helper
                    or (p.endswith("/**") and helper.startswith(p[:-2]))
                    for p in paths
                )
                self.assertTrue(
                    covered,
                    f"{event}.paths does not cover {helper}, so editing it would "
                    f"not run the guards that source it",
                )

    def test_guard_job_still_exists(self):
        """The trigger is only meaningful while the job it exists for is present."""
        self.assertIn("convergence-plan-guards:", self.text)

    def test_branch_list_matches_the_canonical_622_fix(self):
        """Two divergent fixes for #622 must not both land.

        #624 and this branch both widened the trigger. If they disagree on the
        branch form, merging both leaves whichever hunk won, and the test that
        describes the other form then fails for a reason unrelated to any real
        defect. Asserting the exact canonical list keeps the two in sync and
        makes a future divergence a test failure rather than a silent merge
        outcome.
        """
        branches = listed_under(trigger_block(self.text, "pull_request"), "branches")
        self.assertEqual(
            sorted(branches),
            sorted(["main", *RELEASE_BRANCHES]),
            "the pull_request branch list diverged from the canonical #622 fix",
        )


if __name__ == "__main__":
    unittest.main()
