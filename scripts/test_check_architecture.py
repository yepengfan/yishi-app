#!/usr/bin/env python3
"""Unit tests for scripts/check-architecture.py (Python stdlib only)."""

from __future__ import annotations

import importlib.util
import plistlib
import tempfile
import unittest
from pathlib import Path

SCRIPT_PATH = Path(__file__).resolve().parent / "check-architecture.py"
SPEC = importlib.util.spec_from_file_location("check_architecture", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
check_architecture = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(check_architecture)


class CheckArchitectureTests(unittest.TestCase):
    def _write(self, root: Path, rel: str, content: str) -> Path:
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        return path

    def test_yishi_core_rejects_ui_imports_but_allows_comments(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(
                root,
                "apple/Sources/YishiCore/Clean.swift",
                "// import SwiftUI\n/* import Charts */\nimport Foundation\n",
            )
            self.assertEqual(check_architecture.check_yishi_core(root), [])

            self._write(
                root,
                "apple/Sources/YishiCore/Leaky.swift",
                "import Foundation\nimport SwiftUI\n@testable import AppKit\n",
            )
            violations = check_architecture.check_yishi_core(root)
            self.assertEqual(len(violations), 2)
            self.assertIn("SwiftUI", violations[0])
            self.assertIn("AppKit", violations[1])

    def test_cloudkit_imports_are_isolated_to_yishi_sync(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(root, "apple/Sources/YishiCore/Offline.swift", "import CloudKit\n")
            self._write(root, "apple/Sources/YishiUI/Leaky.swift", "import YishiSync\n")
            self._write(root, "apple/YishiAppHost/App.swift", "import YishiSync\nimport CloudKit\n")
            self._write(root, "apple/Sources/YishiSync/Adapter.swift", "import CloudKit\nimport YishiCore\n")
            self.assertEqual(len(check_architecture.check_yishi_core(root)), 1)
            violations = check_architecture.check_yishi_sync(root)
            self.assertEqual(len(violations), 2)
            self.assertIn("YishiUI cannot import 'YishiSync'", violations[0])
            self.assertIn("YishiAppHost cannot import 'CloudKit'", violations[1])

    def test_yishi_ui_rejects_file_manager_and_hardcoded_colors_except_palette(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(
                root,
                "apple/Sources/YishiUI/YishiPalette.swift",
                "import SwiftUI\nlet c = Color(.sRGB, red: 0.5, green: 0.2, blue: 0.1)\nlet u = UIColor(red: 1, green: 0, blue: 0, alpha: 1)\n",
            )
            self._write(
                root,
                "apple/Sources/YishiUI/CleanView.swift",
                "import SwiftUI\n// Do not use .orange or Color(red: 1, green: 0, blue: 0)\nlet x = YishiPalette.focus\n",
            )
            self.assertEqual(check_architecture.check_yishi_ui(root), [])

            self._write(
                root,
                "apple/Sources/YishiUI/BadView.swift",
                (
                    "import SwiftUI\n"
                    "let fm = FileManager.default\n"
                    "let a = Color(red: 1, green: 0, blue: 0)\n"
                    "let b = Color.orange\n"
                    "let c = Text(\"hi\").foregroundStyle(.blue)\n"
                    "let d = NSColor(white: 1, alpha: 1)\n"
                ),
            )
            violations = check_architecture.check_yishi_ui(root)
            self.assertEqual(len(violations), 5)

    def test_yishi_ui_catches_multiline_colors_color_spaces_and_platform_palettes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(
                root,
                "apple/Sources/YishiUI/SneakyColorsView.swift",
                (
                    "import SwiftUI\n"
                    "let srgbMulti = Color(\n"
                    "    .sRGB,\n"
                    "    red: 1, green: 0.5, blue: 0\n"
                    ")\n"
                    "let redMulti = Color(\n"
                    "    red: 0.9, green: 0.1, blue: 0.1\n"
                    ")\n"
                    "let p3 = Color(.displayP3, red: 0.8, green: 0.2, blue: 0.2)\n"
                    "let linear = Color(.sRGBLinear, white: 0.5)\n"
                    "let nsPalette = Color(nsColor: NSColor.orange)\n"
                    "let uiPalette = Color(uiColor: UIColor.blue)\n"
                ),
            )
            violations = check_architecture.check_yishi_ui(root)
            self.assertEqual(len(violations), 6)
            self.assertTrue(any(":2:" in v and "RGBColorSpace" in v for v in violations))
            self.assertTrue(any(":6:" in v and "Color(red:" in v for v in violations))
            self.assertTrue(any(":9:" in v and ".displayP3" in v for v in violations))
            self.assertTrue(any(":10:" in v and ".sRGBLinear" in v for v in violations))
            self.assertTrue(any(":11:" in v and "NSColor.orange" in v for v in violations))
            self.assertTrue(any(":12:" in v and "UIColor.blue" in v for v in violations))

    def test_privacy_manifests_name_the_required_reason_apis_of_their_bundle(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(root, "apple/Sources/YishiCore/Kept.swift", "// UserDefaults\nlet kept = UserDefaults.standard\n")
            self._write(root, "apple/Sources/YishiSync/Age.swift", "let age = ProcessInfo.processInfo.systemUptime\n")
            self._write(root, "apple/Sources/YishiSync/Calls.swift", "let state = restart(1), size = status(2)\n")
            violations = check_architecture.check_privacy_manifests(root)
            self.assertEqual(len(violations), 3)
            self.assertIn("Kept.swift:2: 'UserDefaults'", violations[0])

            def declare(bundle: str, *entries: tuple[str, list[str]]) -> None:
                types = [
                    {"NSPrivacyAccessedAPIType": f"NSPrivacyAccessedAPICategory{name}", "NSPrivacyAccessedAPITypeReasons": why}
                    for name, why in entries
                ]
                content = plistlib.dumps({"NSPrivacyAccessedAPITypes": types}).decode()
                self._write(root, f"apple/{bundle}/PrivacyInfo.xcprivacy", content)

            declare("YishiAppHost", ("UserDefaults", ["CA92.1"]), ("SystemBootTime", []))
            declare("YishiWidgetsExtension", ("UserDefaults", ["CA92.1"]))
            violations = check_architecture.check_privacy_manifests(root)
            self.assertEqual(len(violations), 1, "A category without a reason does not count.")
            self.assertIn("NSPrivacyAccessedAPICategorySystemBootTime", violations[0])

            # The widget extension does not link YishiSync, so only the app has to name it.
            declare("YishiAppHost", ("UserDefaults", ["CA92.1"]), ("SystemBootTime", ["35F9.1"]))
            self.assertEqual(check_architecture.check_privacy_manifests(root), [])

    def test_em_dash_ban_checks_target_extensions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            good_md = self._write(root, "docs/ok.md", "Plain dash - only.\n")
            bad_md = self._write(root, "docs/bad.md", f"Bad {check_architecture.EM_DASH} dash.\n")
            bad_swift = self._write(
                root,
                "apple/Sources/YishiCore/Bad.swift",
                f"// comment {check_architecture.EM_DASH} bad\n",
            )
            bad_feature = self._write(
                root,
                "specs/features/bad.feature",
                f"Feature: Bad {check_architecture.EM_DASH} feature\n",
            )
            ignored_txt = self._write(root, "notes.txt", f"ignored {check_architecture.EM_DASH}\n")

            violations = check_architecture.check_em_dashes(
                root,
                files=[good_md, bad_md, bad_swift, bad_feature, ignored_txt],
            )
            self.assertEqual(len(violations), 3)
            self.assertTrue(any("docs/bad.md:1" in v for v in violations))
            self.assertTrue(any("Bad.swift:1" in v for v in violations))
            self.assertTrue(any("specs/features/bad.feature:1" in v for v in violations))

    def test_yishi_core_rejects_activitykit_widgetkit_and_eventkit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(
                root,
                "apple/Sources/YishiCore/LeakyActivity.swift",
                "import Foundation\nimport ActivityKit\nimport WidgetKit\nimport EventKit\n",
            )
            violations = check_architecture.check_yishi_core(root)
            self.assertEqual(len(violations), 3)
            self.assertIn("ActivityKit", violations[0])
            self.assertIn("WidgetKit", violations[1])
            self.assertIn("EventKit", violations[2])

    def test_live_activity_and_widgets_enforce_palette_and_no_file_io(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write(
                root,
                "apple/Sources/YishiLiveActivity/BadLiveActivity.swift",
                "import SwiftUI\nlet c = Color.orange\nlet fm = FileManager.default\n",
            )
            self._write(
                root,
                "apple/YishiWidgetsExtension/BadWidget.swift",
                "import SwiftUI\nlet c = Color(red: 1, green: 0, blue: 0)\n",
            )
            violations = check_architecture.check_yishi_ui(root)
            self.assertEqual(len(violations), 3)
            self.assertTrue(any("YishiLiveActivity" in v and "Color.orange" in v for v in violations))
            self.assertTrue(any("YishiLiveActivity" in v and "FileManager" in v for v in violations))
            self.assertTrue(any("YishiWidgetsExtension" in v and "Color(red:" in v for v in violations))

    def test_widget_modules_cannot_reach_the_replay_room(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = "import RealityKit\nimport YishiReplayRoom\n"
            self._write(root, "apple/Sources/YishiUI/Leaky.swift", source)
            self._write(root, "apple/YishiWidgetsExtension/Leaky.swift", source)
            self._write(root, "apple/Sources/YishiReplayRoom/Room.swift", "import RealityKit\n")
            violations = check_architecture.check_replay_room(root)
            self.assertEqual(len(violations), 4)
            self.assertFalse(any("Room.swift" in v for v in violations))


if __name__ == "__main__":
    unittest.main()
