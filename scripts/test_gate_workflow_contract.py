"""Keep CI job names and their selected checks aligned with ADR-0018."""

import re
import json
import os
import subprocess
import sys
import textwrap
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def workflow_job(source: str, job_id: str) -> str:
    match = re.search(rf"^  {re.escape(job_id)}:\s*$", source, re.MULTILINE)
    if match is None:
        raise AssertionError(f"missing workflow job: {job_id}")
    next_job = re.search(r"^  [a-zA-Z0-9_-]+:\s*$", source[match.end():], re.MULTILINE)
    end = match.end() + next_job.start() if next_job else len(source)
    return source[match.start():end]


class GateWorkflowContractTest(unittest.TestCase):
    def test_required_check_rejects_failure_skip_and_cancellation(self):
        workflow = (ROOT / '.github/workflows/gate.yml').read_text(encoding='utf-8')
        job = workflow_job(workflow, 'required')
        self.assertIn('if: always()', job)
        needs = re.search(r'needs: \[([^\]]+)\]', job)[1]
        dependencies = {item.strip() for item in needs.split(',')}
        jobs = set(re.findall(r'^  ([\w-]+):$', workflow.split('jobs:\n')[1], re.M))
        self.assertEqual(dependencies, jobs - {'required'})
        script = textwrap.dedent(job.split("python3 - <<'PY'\n")[1].rsplit('          PY', 1)[0])
        for status in ('success', 'failure', 'cancelled', 'skipped'):
            with self.subTest(status=status):
                results = {name: {'result': 'success'} for name in dependencies}
                results[next(iter(results))]['result'] = status
                result = subprocess.run([sys.executable, '-c', script],
                                        env={**os.environ, 'RESULTS': json.dumps(results)},
                                        capture_output=True)
                self.assertEqual(result.returncode == 0, status == 'success')

    def test_release_reuses_ci_instead_of_maintaining_another_gate(self):
        source = (ROOT / '.github/workflows/release.yml').read_text(encoding='utf-8')
        job = workflow_job(source, 'release-verify')
        self.assertIn('uses: ./.github/workflows/gate.yml', job)
        self.assertNotIn('run-gate.sh', job)

    def test_agent_text_checks_have_a_test_tier_job(self):
        workflow = (ROOT / ".github/workflows/gate.yml").read_text(encoding="utf-8")
        job = workflow_job(workflow, "ci-contracts")
        self.assertIn("run: bash .github/scripts/run-gate.sh agent-test", job)

    def test_dart_static_job_does_not_run_tests(self):
        workflow = (ROOT / ".github/workflows/gate.yml").read_text(encoding="utf-8")
        job = workflow_job(workflow, "ci-dart-analysis")
        self.assertIn("run: bash .github/scripts/run-gate.sh dart-static", job)
        self.assertNotRegex(job, r"\b(?:flutter|dart)\s+test\b|python\s+-m\s+unittest")

    def test_release_gate_includes_agent_text_checks(self):
        runner = (ROOT / ".github/scripts/run-gate.sh").read_text(encoding="utf-8")
        all_branch = runner.split("    all)\n", 1)[1].split(";;", 1)[0]
        self.assertIn("run_agent_test", all_branch)
        self.assertIn("agent-test) run_agent_test", runner)


if __name__ == "__main__":
    unittest.main()
