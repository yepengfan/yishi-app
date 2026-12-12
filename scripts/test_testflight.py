import os
from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = "yepengfan/yishi-app/.github/workflows/release.yml"
TAG = "refs/tags/v0.1.7"
MAIN = "refs/heads/main"
RELEASE_CONTEXT = {
    "GITHUB_ACTIONS": "true",
    "GITHUB_EVENT_NAME": "push",
    "GITHUB_REF": TAG,
    "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{TAG}",
}
DRY_RUN_CONTEXT = {
    "GITHUB_ACTIONS": "true",
    "GITHUB_EVENT_NAME": "workflow_dispatch",
    "GITHUB_REF": MAIN,
    "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{MAIN}",
    "RELEASE_MODE": "dry-run",
}
BUILD = (["bash", "scripts/testflight.sh", "build", "iOS"], "Set RELEASE_DIR")
COMMANDS = (
    BUILD,
    (["bash", "scripts/testflight.sh", "upload", "macOS"], "Set RELEASE_DIR"),
    (["node", "scripts/wait-for-testflight.mjs", "iOS"], "Expected App Store Connect credentials"),
)


class TestFlightGuardTests(unittest.TestCase):
    def run_script(self, command, context):
        # No release directory or ASC credentials are available to any subprocess.
        return subprocess.run(
            command,
            cwd=ROOT,
            env={"PATH": os.environ["PATH"], **context},
            capture_output=True,
            text=True,
            timeout=10,
        )

    def test_rejects_local_and_other_workflow_contexts(self):
        malformed_tag = "refs/tags/v0.1"
        feature = "refs/heads/feature"
        invalid_contexts = {
            "local": {},
            "outside Actions": {**RELEASE_CONTEXT, "GITHUB_ACTIONS": "false"},
            "different workflow": {
                **RELEASE_CONTEXT,
                "GITHUB_WORKFLOW_REF": f"yepengfan/yishi-app/.github/workflows/ci.yml@{TAG}",
            },
            "branch": {
                **RELEASE_CONTEXT,
                "GITHUB_REF": MAIN,
                "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{MAIN}",
            },
            "malformed tag": {
                **RELEASE_CONTEXT,
                "GITHUB_REF": malformed_tag,
                "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{malformed_tag}",
            },
            "manual dispatch on tag": {**RELEASE_CONTEXT, "GITHUB_EVENT_NAME": "workflow_dispatch"},
            "workflow from another ref": {
                **RELEASE_CONTEXT,
                "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{MAIN}",
            },
            "dispatch without dry run": {**DRY_RUN_CONTEXT, "RELEASE_MODE": ""},
            "dry run off main": {
                **DRY_RUN_CONTEXT,
                "GITHUB_REF": feature,
                "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{feature}",
            },
        }
        for name, context in invalid_contexts.items():
            for command, input_error in COMMANDS:
                with self.subTest(context=name, command=command):
                    result = self.run_script(command, context)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("docs/release.md", result.stderr)
                    self.assertNotIn(input_error, result.stderr)

    def test_release_tag_context_reaches_input_validation(self):
        for command, input_error in COMMANDS:
            with self.subTest(command=command):
                result = self.run_script(command, RELEASE_CONTEXT)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(input_error, result.stderr)
                self.assertNotIn("docs/release.md", result.stderr)

    def test_main_dry_run_only_allows_build(self):
        for command, input_error in COMMANDS:
            with self.subTest(command=command):
                result = self.run_script(command, DRY_RUN_CONTEXT)
                self.assertNotEqual(result.returncode, 0)
                if command == BUILD[0]:
                    self.assertIn(input_error, result.stderr)
                    self.assertNotIn("docs/release.md", result.stderr)
                else:
                    self.assertIn("docs/release.md", result.stderr)
                    self.assertNotIn(input_error, result.stderr)
