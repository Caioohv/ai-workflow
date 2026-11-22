"""Checks for workflow/verify.sh using a throwaway Node project."""

from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("node") and shutil.which("npm"), "needs node and npm")
class VerifyTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory(prefix="ai-workflow-verify-")
        self.addCleanup(workspace.cleanup)
        self.project = Path(workspace.name)
        (self.project / "workflow").mkdir()
        shutil.copy2(REPO / "workflow/verify.sh", self.project / "workflow/verify.sh")

    def verify(self, scripts, *args):
        (self.project / "package.json").write_text(json.dumps({"name": "x", "version": "1.0.0", "scripts": scripts}))
        env = {**os.environ, "VERIFY_TAIL": "3"}
        return subprocess.run(
            ["bash", str(self.project / "workflow/verify.sh"), *args],
            capture_output=True, text=True, env=env,
        )

    def test_reports_one_line_per_check_and_only_failure_tails(self):
        result = self.verify({
            "lint": "echo lint-noise",
            "type-check": "echo typed",
            "test": 'echo "Error: no test specified" && exit 1',
            "build": "echo first && echo boom && exit 3",
        })
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertRegex(result.stdout, r"ok   lint")
        self.assertRegex(result.stdout, r"ok   type-check")
        self.assertRegex(result.stdout, r"FAIL build")
        self.assertIn("boom", result.stdout)
        self.assertNotIn("lint-noise", result.stdout)
        self.assertNotIn("test", result.stdout.replace("type-check", ""))

    def test_runs_only_requested_checks(self):
        result = self.verify({"lint": "true", "build": "exit 1"}, "lint")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("build", result.stdout)

    def test_failure_output_keeps_errors_and_summary_and_drops_noise(self):
        noise = " && ".join(f"echo progress-{i}" for i in range(20))
        result = self.verify({
            "test": noise + ' && echo "FAIL src/a.spec.ts" && echo "  Expected: 2" && echo "  Received: 3"'
                    ' && echo "    at fn (node_modules/x/index.js:1:1)" && echo "Tests: 1 failed, 9 passed" && exit 1',
        })
        self.assertEqual(result.returncode, 1, result.stdout)
        for line in ("FAIL src/a.spec.ts", "Expected: 2", "Received: 3", "Tests: 1 failed, 9 passed"):
            self.assertIn(line, result.stdout)
        self.assertNotIn("progress-", result.stdout)
        self.assertNotIn("node_modules", result.stdout)
        self.assertNotIn("> x@1.0.0", result.stdout)

    def test_changed_narrows_jest_and_vitest_and_passes_args(self):
        for runner, flag in (("jest", "--onlyChanged"), ("vitest", "--changed")):
            with self.subTest(runner=runner):
                result = self.verify({"test": f"node -e \"console.log('{runner}', process.argv.slice(1).join(' ')); process.exit(1)\""},
                                     "--changed", "test")
                self.assertIn(flag, result.stdout)
        result = self.verify({"test": "node -e \"console.log('ran:', process.argv.slice(1).join(' ')); process.exit(1)\""},
                             "test", "--", "src/a.spec.ts")
        self.assertIn("src/a.spec.ts", result.stdout)
        self.assertNotIn("--onlyChanged", result.stdout)

    def test_no_scripts_is_not_a_failure(self):
        result = self.verify({"dev": "true"})
        self.assertEqual(result.returncode, 0)
        self.assertIn("no checks yet", result.stdout)


if __name__ == "__main__":
    unittest.main()
