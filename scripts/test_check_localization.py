import json
import plistlib
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from check_localization import catalog_errors, extraction_errors, health_purpose_errors, swift_errors


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def catalog(entry):
    return {"sourceLanguage": "en", "strings": {"Title": entry}}


class LocalizationChecks(unittest.TestCase):
    def test_healthkit_purpose_strings_are_required_in_plist_and_both_catalogs(self):
        share = "NSHealthShareUsageDescription"
        update = "NSHealthUpdateUsageDescription"
        entitlements = Path("App.entitlements")
        info = Path("Info.plist")
        production = Path("InfoPlist.xcstrings")
        dev = Path("Dev/InfoPlist.xcstrings")
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / dev.parent).mkdir()
            (root / entitlements).write_bytes(plistlib.dumps({}))
            (root / info).write_bytes(plistlib.dumps({update: " "}))
            (root / production).write_text(json.dumps({"strings": {share: {}, update: {}}}))
            (root / dev).write_text(json.dumps({"strings": {update: {}}}))
            self.assertEqual(health_purpose_errors(root, entitlements, info, (production, dev)), [])

            (root / entitlements).write_bytes(plistlib.dumps({"com.apple.developer.healthkit": True}))
            errors = health_purpose_errors(root, entitlements, info, (production, dev))
            self.assertEqual(len(errors), 3)
            self.assertTrue(any(str(info) in error and share in error for error in errors))
            self.assertTrue(any(str(info) in error and update in error for error in errors))
            self.assertTrue(any(str(dev) in error and share in error for error in errors))

            (root / info).write_bytes(plistlib.dumps({share: "Read sessions", update: "Save sessions"}))
            (root / dev).write_text((root / production).read_text())
            self.assertEqual(health_purpose_errors(root, entitlements, info, (production, dev)), [])

    def test_translated_entries_and_plural_branches_pass(self):
        entry = {
            "comment": "Toolbar title",
            "localizations": {
                "en": {"variations": {"plural": {"one": unit("One item"), "other": unit("Items")}}},
                "zh-Hans": unit("项目"),
            },
        }
        self.assertEqual(catalog_errors(catalog(entry)), [])

    def test_missing_stale_and_empty_values_fail(self):
        entry = {
            "extractionState": "stale",
            "localizations": {"en": unit(" "), "zh-Hans": unit("标题", "needs_review")},
        }
        errors = "\n".join(catalog_errors(catalog(entry)))
        for expected in ("comment", "stale", "en", "zh-Hans"):
            self.assertIn(expected, errors)
        del entry["localizations"]["zh-Hans"]
        self.assertIn("zh-Hans", "\n".join(catalog_errors(catalog(entry))))

    def test_pomodoro_wording_fails_in_every_language_and_branch(self):
        entry = {
            "comment": "Session count",
            "localizations": {
                "en": {"variations": {"plural": {"one": unit("1 Pomodoro"), "other": unit("%lld focus sessions")}}},
                "zh-Hans": unit("%lld 个番茄"),
            },
        }
        errors = catalog_errors(catalog(entry))
        self.assertEqual(len(errors), 2)
        self.assertIn("en/plural/one", errors[0])
        self.assertIn("zh-Hans", errors[1])

    def test_untranslated_plural_branch_fails(self):
        entry = {
            "comment": "Queue count",
            "localizations": {
                "en": {"variations": {"plural": {"one": unit("1 item"), "other": unit("%lld items", "new")}}},
                "zh-Hans": unit("%lld 项"),
            },
        }
        self.assertIn("other", "\n".join(catalog_errors(catalog(entry))))

    def test_cjk_literals_are_detected_and_comments_are_allowed(self):
        self.assertEqual(swift_errors('// 示例\nlet text = "Example"'), [])
        self.assertEqual(len(swift_errors('let text = #"示例"#')), 1)
        self.assertEqual(len(swift_errors('let text = """\n示例\n"""')), 1)
        self.assertEqual(len(swift_errors('let text = "\\(fallback("示例"))"')), 1)

    def test_extraction_reports_missing_and_obsolete_catalog_entries(self):
        errors = "\n".join(extraction_errors({"Pending": {}}, {"Complete"}))
        self.assertIn("missing from catalog: 'Complete'", errors)
        self.assertIn("missing from extraction: 'Pending'", errors)
