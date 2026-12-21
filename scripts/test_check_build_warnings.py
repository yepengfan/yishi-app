"""Fail an Xcode build log that reports any compiler, linker or build tool warning."""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKER = ROOT / "scripts" / "check_build_warnings.py"
APP_INTENTS_WARNING = (
    "/repo/apple/YishiWidgetsExtension/YishiWidgetsBundle.swift:7: warning: Remove "
    "'YishiWidgets.TaskWidgetIntentsPackage' from 'includedPackages', as 'YishiWidgets' is "
    "statically linked into this target and its App Intents metadata is already included"
)


def run_checker(*logs: str) -> subprocess.CompletedProcess:
    with tempfile.TemporaryDirectory() as directory:
        paths = []
        for index, text in enumerate(logs):
            path = Path(directory) / f"build-{index}.log"
            path.write_text(text, encoding="utf-8")
            paths.append(str(path))
        return subprocess.run(
            [sys.executable, str(CHECKER), *paths],
            capture_output=True,
            text=True,
            check=False,
        )


class BuildWarningsTests(unittest.TestCase):
    def test_reports_each_app_intents_metadata_warning_once(self) -> None:
        log = (
            "ExtractAppIntentsMetadata (in target 'YishiWidgetsExtension' from project 'Yishi')\n"
            f"{APP_INTENTS_WARNING}\n"
            f"{APP_INTENTS_WARNING}\n"
            "** BUILD SUCCEEDED **\n"
        )
        result = run_checker(log)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(result.stdout.count(APP_INTENTS_WARNING), 1, result.stdout)

    def test_reports_compiler_and_linker_warnings_across_logs(self) -> None:
        compiler = "/repo/apple/Sources/YishiUI/View.swift:12:5: warning: initialization of immutable value 'x' was never used"
        linker = "ld: warning: ignoring duplicate libraries: '-lc++'"
        result = run_checker(f"{compiler}\n", f"{linker}\n")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(compiler, result.stdout)
        self.assertIn(linker, result.stdout)

    def test_reports_warnings_logged_with_a_process_prefix(self) -> None:
        tool = (
            "2026-12-21 17:13:36.501 appintentsmetadataprocessor[5507:7242480] warning: "
            "Metadata extraction skipped, no AppIntents.framework dependency found"
        )
        result = run_checker(f"{tool}\n")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(tool, result.stdout)

    def test_accepts_a_clean_build_that_mentions_warning_settings(self) -> None:
        log = (
            "    export SWIFT_SUPPRESS_WARNINGS\\=NO\n"
            "    export SWIFT_TREAT_WARNINGS_AS_ERRORS\\=YES\n"
            "    clang -Wno-unused-parameter -Werror=return-type -c main.m\n"
            "** BUILD SUCCEEDED **\n"
        )
        result = run_checker(log)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_rejects_a_missing_log(self) -> None:
        result = subprocess.run(
            [sys.executable, str(CHECKER), "/nonexistent/yishi-build.log"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
