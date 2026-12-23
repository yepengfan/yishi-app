import os
from pathlib import Path
import plistlib
import subprocess
from tempfile import TemporaryDirectory
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = "yepengfan/yishi-app/.github/workflows/release.yml"
TAG = "refs/tags/v0.1.7"
MAIN = "refs/heads/main"
FEATURE = "refs/heads/yepengfan/cloud-signing"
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
            "dispatch without dry run on tag": {**RELEASE_CONTEXT, "GITHUB_EVENT_NAME": "workflow_dispatch"},
            "workflow from another ref": {
                **RELEASE_CONTEXT,
                "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{MAIN}",
            },
            "dispatch without dry run": {**DRY_RUN_CONTEXT, "RELEASE_MODE": ""},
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

    def test_dispatch_only_allows_build_on_any_ref(self):
        for ref in (MAIN, FEATURE, TAG):
            context = {**DRY_RUN_CONTEXT, "GITHUB_REF": ref, "GITHUB_WORKFLOW_REF": f"{WORKFLOW}@{ref}"}
            for command, input_error in COMMANDS:
                with self.subTest(ref=ref, command=command):
                    result = self.run_script(command, context)
                    self.assertNotEqual(result.returncode, 0)
                    if command == BUILD[0]:
                        self.assertIn(input_error, result.stderr)
                        self.assertNotIn("docs/release.md", result.stderr)
                    else:
                        self.assertIn("docs/release.md", result.stderr)
                        self.assertNotIn(input_error, result.stderr)

    def test_archive_uses_ad_hoc_signing_without_export_credentials(self):
        with TemporaryDirectory() as directory:
            xcodebuild = Path(directory) / "xcodebuild"
            xcodebuild.write_text(
                '#!/bin/bash\n'
                '[[ -z "${ASC_KEY_PATH:-}${ASC_KEY_ID:-}${ASC_ISSUER_ID:-}" ]] || exit 98\n'
                'printf "%s\\n" "$@"\n'
                'exit 99\n'
            )
            xcodebuild.chmod(0o755)
            for platform in ("iOS", "macOS"):
                with self.subTest(platform=platform):
                    result = self.run_script(
                        ["bash", "scripts/testflight.sh", "build", platform],
                        {
                            **DRY_RUN_CONTEXT,
                            "PATH": f"{directory}:{os.environ['PATH']}",
                            "RELEASE_DIR": directory,
                            "MARKETING_VERSION": "0.1.14",
                            "BUILD_NUMBER": "202612190900",
                            "ASC_KEY_PATH": "/dummy",
                            "ASC_KEY_ID": "dummy",
                            "ASC_ISSUER_ID": "dummy",
                        },
                    )
                    self.assertEqual(result.returncode, 99, result.stderr)
                    args = result.stdout.splitlines()
                    self.assertEqual(args[-1], "archive")
                    self.assertIn(f"generic/platform={platform}", args)
                    self.assertIn("CODE_SIGN_IDENTITY=-", args)
                    self.assertIn("AD_HOC_CODE_SIGNING_ALLOWED=YES", args)
                    self.assertIn("CODE_SIGNING_ALLOWED=YES", args)
                    self.assertIn("CODE_SIGN_STYLE=Manual", args)
                    self.assertIn("PROVISIONING_PROFILE_REQUIRED=NO", args)
                    self.assertIn("PROVISIONING_PROFILE_SUPPORTED=NO", args)
                    self.assertIn("MARKETING_VERSION=0.1.14", args)
                    self.assertIn("CURRENT_PROJECT_VERSION=202612190900", args)
                    self.assertNotIn("-allowProvisioningUpdates", args)
                    self.assertFalse(any(arg.startswith("-authenticationKey") for arg in args))

    def test_archive_must_prove_the_replay_shader_compiled(self):
        with TemporaryDirectory() as directory:
            fake = Path(directory)
            (fake / "xcodebuild").write_text(
                '#!/bin/bash\n'
                '[[ "$1" == -showComponent ]] && printf "Status: installed\\nToolchain Search Path: /toolchain\\n"\n'
                'exit 0\n'
            )
            (fake / "xcode-select").write_text('#!/bin/bash\necho /Applications/Xcode_27.2.app/Contents/Developer\n')
            for tool in ("xcodebuild", "xcode-select"):
                (fake / tool).chmod(0o755)
            result = self.run_script(
                ["bash", "scripts/testflight.sh", "build", "iOS"],
                {
                    **DRY_RUN_CONTEXT,
                    "PATH": f"{directory}:{os.environ['PATH']}",
                    "RELEASE_DIR": directory,
                    "MARKETING_VERSION": "0.1.14",
                    "BUILD_NUMBER": "202612190900",
                },
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("did not compile DayReplay.metal", result.stderr)

    def test_export_options_preserve_distribution_settings(self):
        with (ROOT / "scripts/testflight-export.plist").open("rb") as options:
            self.assertEqual(plistlib.load(options), {
                "destination": "export",
                "iCloudContainerEnvironment": "Production",
                "manageAppVersionAndBuildNumber": False,
                "method": "app-store-connect",
                "signingStyle": "automatic",
                "teamID": "926CZZBG77",
                "testFlightInternalTestingOnly": True,
            })
