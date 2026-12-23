"""Validate the shipped String Catalogs from the repository root."""

import argparse
import json
import plistlib
import re
import sys
from pathlib import Path

LANGUAGES = ("en", "zh-Hans")
HEALTH_PURPOSE_KEYS = ("NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription")
# Match the app host's SDK-specific Info.plist, entitlement, and resource settings.
APP_HOST_PRIVACY_FILES = (
    ("Yishi-iOS.entitlements", "iOS/Info.plist", ("InfoPlist.xcstrings", "Dev/InfoPlist.xcstrings")),
    ("Yishi-macOS.entitlements", "Info.plist", ("macOS/InfoPlist.xcstrings", "macOS/Dev/InfoPlist.xcstrings")),
)
CJK = re.compile(r"[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af\uf900-\ufaff\U00020000-\U000323af]")
# People read "focus sessions"; Pomodoro stays an internal name.
INTERNAL_TERM = re.compile(r"番茄|pomodoro", re.IGNORECASE)
SWIFT_TOKEN = re.compile(
    r'//[^\n]*|/\*.*?\*/|(?P<hashes>\#*)(?P<quote>"""|")'
    r'(?:(?:\\(?P=hashes)\((?:[^()]|\([^()]*\))*\))|'
    r'(?:\\(?P=hashes).)|(?!(?P=quote)(?P=hashes)).)*(?P=quote)(?P=hashes)',
    re.DOTALL,
)


def translation_errors(node, path):
    errors = []
    unit = node.get("stringUnit")
    variations = node.get("variations", {})
    substitutions = node.get("substitutions", {})
    if unit is not None:
        if unit.get("state") != "translated" or not unit.get("value", "").strip():
            errors.append(f"{path}: requires a non-empty translated value")
        if INTERNAL_TERM.search(unit.get("value", "")):
            errors.append(f"{path}: use focus session (专注) instead of Pomodoro (番茄)")
    elif not variations and not substitutions:
        errors.append(f"{path}: missing translation")
    for dimension, variants in variations.items():
        if not variants or (dimension == "plural" and "other" not in variants):
            errors.append(f"{path}/{dimension}: missing default variation")
        for name, variant in variants.items():
            errors.extend(translation_errors(variant, f"{path}/{dimension}/{name}"))
    for name, substitution in substitutions.items():
        errors.extend(translation_errors(substitution, f"{path}/{name}"))
    return errors


def catalog_errors(catalog):
    errors = []
    if catalog.get("sourceLanguage") != "en":
        errors.append("sourceLanguage must be en")
    for key, entry in catalog.get("strings", {}).items():
        if not entry.get("comment", "").strip():
            errors.append(f"{key!r}: missing translator comment")
        if entry.get("extractionState") == "stale":
            errors.append(f"{key!r}: stale key")
        for language in LANGUAGES:
            localization = entry.get("localizations", {}).get(language, {})
            errors.extend(translation_errors(localization, f"{key!r}/{language}"))
    return errors


def health_purpose_errors(root, entitlements, info, catalogs):
    if not plistlib.loads((root / entitlements).read_bytes()).get("com.apple.developer.healthkit"):
        return []

    errors = []
    properties = plistlib.loads((root / info).read_bytes())
    for key in HEALTH_PURPOSE_KEYS:
        value = properties.get(key)
        if not isinstance(value, str) or not value.strip():
            errors.append(f"{info}: HealthKit requires a non-empty {key}")

    for path in catalogs:
        catalog = root / path
        strings = json.loads(catalog.read_text(encoding="utf-8")).get("strings", {}) if catalog.is_file() else {}
        for key in HEALTH_PURPOSE_KEYS:
            if key not in strings:
                errors.append(f"{path}: HealthKit requires a localized {key}")
    return errors


def swift_errors(source):
    return [
        f"{source.count(chr(10), 0, token.start()) + 1}: CJK text in Swift string literal"
        for token in SWIFT_TOKEN.finditer(source)
        if token.group("quote") and CJK.search(token.group())
    ]


def extraction_errors(strings, extracted_keys):
    return [
        *(f"missing from catalog: {key!r}" for key in sorted(extracted_keys - strings.keys())),
        *(f"missing from extraction: {key!r}" for key in sorted(strings.keys() - extracted_keys)),
    ]


def compiler_extractions(derived_data):
    keys_by_module = {}
    for build_dir in derived_data:
        for path in build_dir.glob("Build/Intermediates.noindex/**/*.stringsdata"):
            data = json.loads(path.read_text(encoding="utf-8"))
            parts = Path(data.get("source", "")).parts
            if "Sources" not in parts:
                continue
            module = parts[parts.index("Sources") + 1]
            keys = keys_by_module.setdefault(module, set())
            keys.update(item["key"] for item in data.get("tables", {}).get("Localizable", []))
    return keys_by_module


def main(root, derived_data):
    apple = root / "apple"
    source_dirs = (apple / "Sources", apple / "YishiAppHost", apple / "YishiWidgetsExtension")
    catalog_count = entry_count = 0
    errors = []
    extracted = compiler_extractions(derived_data)
    host = Path("apple/YishiAppHost")
    for entitlements, info, catalogs in APP_HOST_PRIVACY_FILES:
        errors.extend(health_purpose_errors(root, host / entitlements, host / info, tuple(host / path for path in catalogs)))
    for directory in source_dirs:
        for path in sorted(directory.rglob("*.xcstrings")):
            data = json.loads(path.read_text(encoding="utf-8"))
            catalog_count += 1
            entry_count += len(data.get("strings", {}))
            errors.extend(f"{path.relative_to(root)}: {error}" for error in catalog_errors(data))
            if path.name == "Localizable.xcstrings" and path.parent.name in extracted:
                errors.extend(
                    f"{path.relative_to(root)}: {error}"
                    for error in extraction_errors(data["strings"], extracted[path.parent.name])
                )
        for path in sorted(directory.rglob("*.swift")):
            errors.extend(f"{path.relative_to(root)}:{error}" for error in swift_errors(path.read_text(encoding="utf-8")))
    if not catalog_count:
        errors.append("No String Catalogs found")
    if derived_data:
        for module in sorted({"YishiCore", "YishiUI", "YishiLiveActivity"} - extracted.keys()):
            errors.append(f"No Swift compiler extraction found for {module}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Validated {entry_count} entries in {catalog_count} String Catalogs and checked Swift strings for CJK literals.")
    if derived_data:
        print("Swift compiler extraction matches the shared catalogs across iOS and macOS.")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--derived-data", type=Path, action="append", default=[])
    sys.exit(main(Path(__file__).resolve().parents[1], parser.parse_args().derived_data))
