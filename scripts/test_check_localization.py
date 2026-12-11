import unittest

from check_localization import catalog_errors, extraction_errors, swift_errors


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def catalog(entry):
    return {"sourceLanguage": "en", "strings": {"Title": entry}}


class LocalizationChecks(unittest.TestCase):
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
