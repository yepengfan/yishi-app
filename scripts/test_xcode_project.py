from collections import Counter
from pathlib import Path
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
