"""Pin the convergence guards to an executable, read-only CI job.

The workflow used to list the validator under path filters without executing
it. A changed validator or a broken fail-closed guard could therefore remain
green by absence. These tests ensure the schema-drift workflow both triggers
for its active integration branches and runs the actual local-only controls.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "schema-drift.yml"
CANONICAL_CI = ROOT / ".github" / "workflows" / "ci.yml"

REQUIRED_BRANCHES = (
    "main",
    "release/pre-ads-combined",
    "reconcile/pre-ads-final-certification",
)
REQUIRED_GUARD_PATHS = (
    "scripts/test_convergence_guards.sh",
    "scripts/test_verifier_negatives.sh",
    "tests/test_schema_drift_convergence_gates.py",
    "tests/test_ci_pull_request_trigger_covers_release_branches.py",
)
REQUIRED_COMMANDS = (
    "python3 scripts/validate_convergence_plan.py --quiet",
    "bash scripts/test_convergence_guards.sh",
    "bash scripts/test_verifier_negatives.sh",
    "python3 tests/test_ci_pull_request_trigger_covers_release_branches.py",
    "python3 tests/test_schema_drift_convergence_gates.py",
)


def _block(lines, header_regex, base_indent):
    start = next(
        (index for index, line in enumerate(lines) if re.match(header_regex, line)),
        None,
    )
    if start is None:
        return None
    result = [lines[start]]
    for line in lines[start + 1:]:
        if not line.strip() or line.lstrip().startswith("#"):
            result.append(line)
            continue
        if len(line) - len(line.lstrip()) <= base_indent:
            break
        result.append(line)
    return result


def _branch_names(text, event):
    lines = text.splitlines()
    on_block = _block(lines, r"^on:\s*$", 0)
    if on_block is None:
        return []
    event_block = _block(on_block, rf"^  {re.escape(event)}:\s*$", 2)
    if event_block is None:
        return []
    branches = _block(event_block, r"^    branches:\s*$", 4)
    if branches is None:
        return []
    return [
        match.group(1).strip()
        for line in branches[1:]
        if (match := re.match(r"^\s*-\s*(.+?)\s*$", line))
    ]


def _path_block(text, event):
    lines = text.splitlines()
    on_block = _block(lines, r"^on:\s*$", 0)
    event_block = _block(on_block or [], rf"^  {re.escape(event)}:\s*$", 2)
    return _block(event_block or [], r"^    paths:\s*$", 4) or []


class SchemaDriftConvergenceGates(unittest.TestCase):
    def test_release_branch_triggers_match_canonical_ci(self):
        schema_branches = _branch_names(WORKFLOW.read_text(), "pull_request")
        ci_branches = _branch_names(CANONICAL_CI.read_text(), "pull_request")
        self.assertEqual(schema_branches, list(REQUIRED_BRANCHES))
        self.assertEqual(ci_branches, list(REQUIRED_BRANCHES))

    def test_guard_scripts_and_self_test_trigger_the_workflow(self):
        for event in ("pull_request", "push"):
            paths = _path_block(WORKFLOW.read_text(), event)
            for required in REQUIRED_GUARD_PATHS:
                self.assertIn(
                    f"      - '{required}'",
                    paths,
                    f"{required} must trigger schema-drift on {event}",
                )

    def test_job_executes_every_fail_closed_gate(self):
        job = _block(
            WORKFLOW.read_text().splitlines(),
            r"^  convergence-plan-guards:\s*$",
            2,
        )
        self.assertIsNotNone(job, "convergence-plan-guards job is missing")
        joined = "\n".join(job or [])
        for command in REQUIRED_COMMANDS:
            self.assertIn(command, joined)
        self.assertIn("permissions:", joined)
        self.assertIn("contents: read", joined)

    def test_guard_job_does_not_receive_database_secrets(self):
        job = _block(
            WORKFLOW.read_text().splitlines(),
            r"^  convergence-plan-guards:\s*$",
            2,
        )
        joined = "\n".join(job or [])
        self.assertNotIn("secrets.", joined)
        self.assertNotIn("SUPABASE_DB_URL", joined)
        self.assertNotIn("AVENIZE_AUDIT_DB_URL", joined)


if __name__ == "__main__":
    unittest.main()
