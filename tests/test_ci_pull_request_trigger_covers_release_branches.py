"""The canonical CI suite must run on the branches the release integrates through.

THE DEFECT THIS PINS
--------------------
Issue #816. `.github/workflows/ci.yml` triggered on pull requests into `main`
only. The ads-gate release and every stacked certification PR target
`release/pre-ads-combined` and `reconcile/pre-ads-final-certification`, not
`main`, so typecheck, lint, unit tests, contract gates, migration apply and the
convergence guards never ran on those PRs. A check that cannot run cannot fail,
so a green check there was green by absence.

This is the same defect class as #622, which fixed `schema-drift.yml` one
workflow over. The required branch list is the exact set `schema-drift.yml` uses
after #617, so the two workflows gate the same integration targets.

WHY THIS IS A TEXT PARSER
-------------------------
The repository ships no YAML dependency and this suite runs under
`python3 -m unittest`, so the test parses the workflow as text. It handles both
the inline (`branches: [main]`) and block-list forms so a revert to the old
inline trigger is still detected rather than silently unparsed.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "ci.yml"

REQUIRED_BRANCHES = (
    "main",
    "release/pre-ads-combined",
    "reconcile/pre-ads-final-certification",
)


def _block(lines, header_regex, base_indent):
    """Lines from a header to the next non-blank line indented at or above it."""
    start = None
    for i, line in enumerate(lines):
        if re.match(header_regex, line):
            start = i
            break
    if start is None:
        return None
    out = [lines[start]]
    for line in lines[start + 1:]:
        if not line.strip() or line.lstrip().startswith("#"):
            out.append(line)
            continue
        if len(line) - len(line.lstrip()) <= base_indent:
            break
        out.append(line)
    return out


def pull_request_branches(text):
    """The branch names under `on.pull_request.branches`, inline or block form."""
    on = _block(text.splitlines(), r"^on:\s*$", 0)
    if on is None:
        return []
    pr = _block(on, r"^  pull_request:\s*$", 2)
    if pr is None:
        return []
    branches = _block(pr, r"^    branches:\s*", 4)
    if branches is None:
        return []

    after = branches[0].split("branches:", 1)[1].strip()
    if after.startswith("["):
        inner = after.strip("[]").strip()
        return [item.strip().strip("'\"") for item in inner.split(",") if item.strip()]

    names = []
    for line in branches[1:]:
        match = re.match(r"^\s*-\s*(.+?)\s*$", line)
        if match:
            names.append(match.group(1).strip().strip("'\""))
    return names


def missing_required_branches(text):
    have = set(pull_request_branches(text))
    return [branch for branch in REQUIRED_BRANCHES if branch not in have]


class CiTriggerCoversReleaseBranches(unittest.TestCase):
    def test_required_release_branches_are_covered(self) -> None:
        missing = missing_required_branches(WORKFLOW.read_text())
        self.assertFalse(
            missing,
            f"ci.yml pull_request trigger is missing {missing}; the canonical CI "
            "suite would be green by absence on those release PRs (issue #816)",
        )

    def test_parser_reads_the_real_trigger(self) -> None:
        # Positive control: a parser that returned [] would make the guard above
        # fail, and one that returned everything would make it vacuous. Pin that
        # it reads the actual file.
        self.assertIn("main", pull_request_branches(WORKFLOW.read_text()))

    def test_adversarial_control_detects_a_removed_branch(self) -> None:
        # A guard that refuses everything is as useless as one that passes
        # everything. This control proves removal is detected.
        minimal = (
            "on:\n"
            "  pull_request:\n"
            "    branches:\n"
            "      - main\n"
        )
        self.assertEqual(
            missing_required_branches(minimal),
            ["release/pre-ads-combined", "reconcile/pre-ads-final-certification"],
        )

    def test_parser_still_detects_the_old_inline_form(self) -> None:
        # The pre-fix trigger was `branches: [main]`; a revert must fail the guard,
        # not slip past the parser.
        inline = (
            "on:\n"
            "  pull_request:\n"
            "    branches: [main, release/pre-ads-combined]\n"
        )
        self.assertEqual(
            missing_required_branches(inline),
            ["reconcile/pre-ads-final-certification"],
        )

    def test_workflow_does_not_inject_unused_supabase_secrets(self) -> None:
        workflow = WORKFLOW.read_text()
        for name in ("SUPABASE_TEST_URL", "SUPABASE_TEST_KEY"):
            self.assertNotIn(
                name,
                workflow,
                f"{name} must not be exposed to pull-request jobs; no CI step consumes it",
            )


if __name__ == "__main__":
    unittest.main()
