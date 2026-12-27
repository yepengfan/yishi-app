from collections import Counter
from pathlib import Path
import plistlib
import re
import unittest


class XcodeProjectTests(unittest.TestCase):
    def test_object_ids_are_unique(self):
        project = Path(__file__).resolve().parent.parent / "apple/Yishi.xcodeproj/project.pbxproj"
        source = project.read_text()
        # Top-level objects use two tabs. Nested dictionaries may reference the same IDs.
        objects = Counter(re.findall(r"^\t\t([A-F0-9]{24})(?: /\*[^\n]*?\*/)? = \{", source, re.M))

        self.assertTrue(objects, "No Xcode project object declarations found")
        duplicates = {identifier: count for identifier, count in objects.items() if count > 1}
        self.assertEqual(duplicates, {})

    def test_app_targets_have_the_time_sensitive_entitlement(self):
        apple = Path(__file__).resolve().parent.parent / "apple"
        project = (apple / "Yishi.xcodeproj/project.pbxproj").read_text()
        paths = re.findall(r'"CODE_SIGN_ENTITLEMENTS\[sdk=(\w+)\*\]" = "([^"]+)";', project)

        # The app sets one file per platform in both Debug and Release.
        self.assertEqual(Counter(platform for platform, _ in paths), {"iphone": 2, "macosx": 2})
        for platform, path in set(paths):
            with self.subTest(platform=platform):
                entitlements = plistlib.loads((apple / path).read_bytes())
                self.assertIs(entitlements.get("com.apple.developer.usernotifications.time-sensitive"), True)
