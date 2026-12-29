"""Regression control for the ads-readiness runner-label check (issue #1182).

The gate used to require the literal substring 'runs-on: [self-hosted,
avenize-free]', so a workflow declaring extra labels was reported as a wiring
FAILURE even though it targeted the runner. These tests pin label membership
and prove the adversarial direction still fails.
"""

import json
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "scripts" / "lib" / "runner-targets.mjs"
GATE = ROOT / "scripts" / "ads-readiness-gate.mjs"

NODE_SCRIPT = r"""
const fs = require('node:fs');
const path = require('node:path');
const helperUrl = process.argv[1];
const root = process.argv[2];
import(helperUrl).then(({ runsOnTargets }) => {
  const read = (p) => fs.readFileSync(path.join(root, p), 'utf8');
  const cert = read('.github/workflows/free-self-hosted-certification.yml');
  const stripped = cert.replace(/, avenize-free/g, '');
  console.log(JSON.stringify({
    cert: runsOnTargets(cert, 'avenize-free'),
    stripped: runsOnTargets(stripped, 'avenize-free'),
    smoke: runsOnTargets(read('.github/workflows/runner-smoke.yml'), 'avenize-free'),
    proof: runsOnTargets(read('.github/workflows/free-ci-proof.yml'), 'avenize-free'),
    empty: runsOnTargets('', 'avenize-free'),
    nullish: runsOnTargets(null, 'avenize-free'),
  }));
}).catch((error) => { console.error(error); process.exit(1); });
"""


class AdsReadinessRunnerLabelTest(unittest.TestCase):
    def test_helper_module_exists(self):
        self.assertTrue(HELPER.is_file(), f"missing helper module {HELPER}")

    def test_label_membership_and_adversarial_control(self):
        completed = subprocess.run(
            ["node", "-e", NODE_SCRIPT, HELPER.as_uri(), str(ROOT)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        result = json.loads(completed.stdout.strip().splitlines()[-1])
        self.assertTrue(result["cert"], "a workflow declaring avenize-free must match")
        self.assertFalse(
            result["stripped"],
            "adversarial control: removing the avenize-free label must still fail",
        )
        self.assertFalse(result["smoke"], "hosted fallback is not avenize-free")
        self.assertFalse(result["proof"], "hosted fallback is not avenize-free")
        self.assertFalse(result["empty"], "absent workflow must not match")
        self.assertFalse(result["nullish"], "null workflow must not match")

    def test_gate_uses_label_membership(self):
        source = GATE.read_text()
        self.assertIn(
            "from './lib/runner-targets.mjs'",
            source,
            "gate must import the membership helper",
        )
        self.assertNotIn(
            "includes('runs-on: [self-hosted, avenize-free]')",
            source,
            "gate must not match the runner with a literal substring",
        )


if __name__ == "__main__":
    unittest.main()
