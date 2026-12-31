#!/usr/bin/env python3
"""Mechanical architecture and repo hygiene guardrails for yepengfan/yishi-app.

Zero third-party dependencies (Python stdlib only).

Checks enforced:
1. YishiCore imports only Foundation and Observation. YishiSync can import
   YishiCore and its system services, and only YishiSync imports CloudKit.
2. UI & Widget boundary: files under apple/Sources/YishiUI/,
   apple/Sources/YishiLiveActivity/, apple/Sources/YishiReplayRoom/, and
   apple/YishiWidgetsExtension/ must not
   use FileManager (direct file I/O) and must not hardcode colors outside
   YishiPalette.swift.
3. Replay room boundary: modules that the widget extension links must not import
   YishiReplayRoom or RealityKit, so widgets never carry the 3D scene.
4. Privacy manifests: the app and the widget extension name every category of
   Apple's required reason APIs that their code uses.
5. Em dash ban: tracked .md, .swift, .yml, .yaml, .py, and .feature files must
   not contain the Unicode em dash (U+2014).
"""

from __future__ import annotations

import argparse
import plistlib
import re
import subprocess
import sys
from pathlib import Path

EM_DASH = "\u2014"
EM_DASH_EXTENSIONS = {".md", ".swift", ".yml", ".yaml", ".py", ".feature"}

CORE_IMPORTS = {"Foundation", "Observation"}
SYNC_IMPORTS = {"CloudKit", "Foundation", "Network", "os", "YishiCore"}
UI_CHECK_DIRS = (
    ("YishiUI", Path("apple/Sources/YishiUI")),
    ("YishiLiveActivity", Path("apple/Sources/YishiLiveActivity")),
    ("YishiReplayRoom", Path("apple/Sources/YishiReplayRoom")),
    ("YishiWidgetsExtension", Path("apple/YishiWidgetsExtension")),
)
WIDGET_DIRS = (
    ("YishiCore", Path("apple/Sources/YishiCore")),
    ("YishiUI", Path("apple/Sources/YishiUI")),
    ("YishiLiveActivity", Path("apple/Sources/YishiLiveActivity")),
    ("YishiWidgets", Path("apple/Sources/YishiWidgets")),
    ("YishiWidgetsExtension", Path("apple/YishiWidgetsExtension")),
)
SWIFT_IMPORT_RE = re.compile(
    r"^\s*(?:@\w+\s+)*"
    r"(?:(?:public|package|internal|fileprivate|private)\s+)?"
    r"import\s+"
    r"(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?"
    r"(\w+)\b"
)

UI_FILE_IO_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("FileManager", re.compile(r"\bFileManager\b")),
)

UI_HARDCODED_COLOR_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("Color(red: ...)", re.compile(r"\bColor\s*\(\s*red\s*:")),
    (
        "Color(RGBColorSpace, ...)",
        re.compile(r"\bColor\s*\(\s*\.(?:sRGB|sRGBLinear|displayP3)\b"),
    ),
    ("Color(hue: ...)", re.compile(r"\bColor\s*\(\s*hue\s*:")),
    ("Color(white: ...)", re.compile(r"\bColor\s*\(\s*white\s*:")),
    ("UIColor(...)", re.compile(r"\bUIColor\s*\(")),
    ("NSColor(...)", re.compile(r"\bNSColor\s*\(")),
    (
        "hardcoded palette color",
        re.compile(
            r"(?<![A-Za-z0-9_])"
            r"(?:(?:UI|NS)?Color)?\.(?:orange|blue|red|green|yellow|purple|pink|indigo|teal|cyan|mint|brown)\b"
        ),
    ),
)


PRIVACY_MANIFESTS: tuple[tuple[Path, tuple[Path, ...]], ...] = (
    (
        Path("apple/YishiAppHost/PrivacyInfo.xcprivacy"),
        (Path("apple/YishiAppHost"), Path("apple/Sources")),
    ),
    (
        Path("apple/YishiWidgetsExtension/PrivacyInfo.xcprivacy"),
        tuple(path for _, path in WIDGET_DIRS),
    ),
)

# The lists of 2026-12-31 in Apple's documentation of NSPrivacyAccessedAPIType. @AppStorage reads and writes UserDefaults.
REQUIRED_REASON_APIS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("NSPrivacyAccessedAPICategoryUserDefaults", re.compile(r"\b(?:NS)?UserDefaults\b|@AppStorage\b")),
    (
        "NSPrivacyAccessedAPICategoryFileTimestamp",
        re.compile(
            r"\b(?:creationDate|modificationDate|fileModificationDate|contentModificationDate(?:Key)?|creationDateKey)\b"
            r"|\b(?:f?getattrlist(?:bulk|at)?|[fl]?stat|fstatat)\s*\("
        ),
    ),
    ("NSPrivacyAccessedAPICategorySystemBootTime", re.compile(r"\bsystemUptime\b|\bmach_absolute_time\b")),
    (
        "NSPrivacyAccessedAPICategoryDiskSpace",
        re.compile(
            r"\bvolume(?:AvailableCapacity\w*|TotalCapacity(?:Key)?)\b|\bsystem(?:Free)?Size\b|\bf?stat(?:v)?fs\s*\("
        ),
    ),
    ("NSPrivacyAccessedAPICategoryActiveKeyboards", re.compile(r"\bactiveInputModes\b")),
)


def strip_swift_comments(source: str) -> str:
    """Remove Swift // and nested /* ... */ comments while preserving line numbers."""
    out: list[str] = []
    i = 0
    n = len(source)
    block_depth = 0
    in_string = False

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if block_depth > 0:
            if ch == "/" and nxt == "*":
                block_depth += 1
                out.append("  ")
                i += 2
            elif ch == "*" and nxt == "/":
                block_depth -= 1
                out.append("  ")
                i += 2
            elif ch == "\n":
                out.append("\n")
                i += 1
            else:
                out.append(" ")
                i += 1
            continue

        if in_string:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(nxt)
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
            continue

        if ch == '"':
            in_string = True
            out.append(ch)
            i += 1
        elif ch == "/" and nxt == "/":
            while i < n and source[i] != "\n":
                out.append(" ")
                i += 1
        elif ch == "/" and nxt == "*":
            block_depth = 1
            out.append("  ")
            i += 2
        else:
            out.append(ch)
            i += 1

    return "".join(out)


def check_yishi_core(root: Path) -> list[str]:
    """Keep YishiCore independent of transport, UI and platform frameworks."""
    return check_imports(root, Path("apple/Sources/YishiCore"), "YishiCore", CORE_IMPORTS, allowed=True)


def check_imports(
    root: Path, directory: Path, name: str, modules: set[str], *, allowed: bool
) -> list[str]:
    """Check each declaration against the allowed or prohibited set for its module."""
    violations: list[str] = []
    for path in sorted((root / directory).rglob("*.swift")):
        rel = path.relative_to(root).as_posix()
        cleaned = strip_swift_comments(path.read_text(encoding="utf-8"))
        for lineno, line in enumerate(cleaned.splitlines(), start=1):
            match = SWIFT_IMPORT_RE.match(line)
            if match and ((match.group(1) in modules) != allowed):
                violations.append(f"{rel}:{lineno}: {name} cannot import '{match.group(1)}'")
    return violations


def check_yishi_sync(root: Path) -> list[str]:
    """Restrict sync dependencies and keep CloudKit behind the adapter."""
    violations = check_imports(root, Path("apple/Sources/YishiSync"), "YishiSync", SYNC_IMPORTS, allowed=True)
    for name, path in UI_CHECK_DIRS:
        violations.extend(check_imports(root, path, name, {"CloudKit", "YishiSync"}, allowed=False))
    for path in (Path("apple/Sources/YishiApp"), Path("apple/YishiAppHost")):
        violations.extend(check_imports(root, path, path.name, {"CloudKit"}, allowed=False))
    return violations


def check_replay_room(root: Path) -> list[str]:
    """Keep the 3D replay room out of every module that widgets link."""
    violations: list[str] = []
    for name, path in WIDGET_DIRS:
        violations.extend(check_imports(root, path, name, {"RealityKit", "YishiReplayRoom"}, allowed=False))
    return violations


def check_yishi_ui(root: Path) -> list[str]:
    """Ensure UI, Live Activity, and Widget sources avoid FileManager I/O and hardcoded colors."""
    violations: list[str] = []

    for scope_name, rel_dir in UI_CHECK_DIRS:
        ui_dir = root / rel_dir
        if not ui_dir.is_dir():
            continue

        for path in sorted(ui_dir.rglob("*.swift")):
            rel = path.relative_to(root).as_posix()
            cleaned = strip_swift_comments(path.read_text(encoding="utf-8"))
            is_palette = scope_name == "YishiUI" and path.name == "YishiPalette.swift"
            file_hits: list[tuple[int, int, str]] = []

            for label, pattern in UI_FILE_IO_PATTERNS:
                for match in pattern.finditer(cleaned):
                    lineno = cleaned.count("\n", 0, match.start()) + 1
                    file_hits.append(
                        (
                            lineno,
                            match.start(),
                            f"{rel}:{lineno}: {scope_name} must not perform direct file I/O ({label})",
                        )
                    )

            if not is_palette:
                for label, pattern in UI_HARDCODED_COLOR_PATTERNS:
                    for match in pattern.finditer(cleaned):
                        lineno = cleaned.count("\n", 0, match.start()) + 1
                        snippet = " ".join(match.group(0).split())
                        file_hits.append(
                            (
                                lineno,
                                match.start(),
                                f"{rel}:{lineno}: {scope_name} must use YishiPalette or system semantic colors "
                                f"instead of {label} ('{snippet}')",
                            )
                        )

            file_hits.sort(key=lambda item: (item[0], item[1]))
            violations.extend(message for _, _, message in file_hits)
    return violations


def check_privacy_manifests(root: Path) -> list[str]:
    """Each bundle names the required reason APIs that its own code uses."""
    violations: list[str] = []
    for manifest, directories in PRIVACY_MANIFESTS:
        path = root / manifest
        entries = plistlib.loads(path.read_bytes()).get("NSPrivacyAccessedAPITypes", []) if path.is_file() else []
        declared = {
            entry.get("NSPrivacyAccessedAPIType") for entry in entries if entry.get("NSPrivacyAccessedAPITypeReasons")
        }
        for source in sorted(file for directory in directories for file in (root / directory).rglob("*.swift")):
            cleaned = strip_swift_comments(source.read_text(encoding="utf-8"))
            for category, pattern in REQUIRED_REASON_APIS:
                match = pattern.search(cleaned)
                if match and category not in declared:
                    lineno = cleaned.count("\n", 0, match.start()) + 1
                    violations.append(
                        f"{source.relative_to(root).as_posix()}:{lineno}: '{match.group(0)}' needs {category} "
                        f"with a reason in {manifest.as_posix()}"
                    )
    return violations


def list_tracked_files(root: Path) -> list[Path]:
    """Return tracked files via git ls-files, falling back to directory walk if not a git repo."""
    try:
        output = subprocess.check_output(
            ["git", "ls-files", "-z"],
            cwd=root,
            text=True,
            stderr=subprocess.DEVNULL,
        )
        return [root / p for p in output.split("\0") if p and (root / p).is_file()]
    except (subprocess.CalledProcessError, FileNotFoundError):
        return [
            p
            for p in sorted(root.rglob("*"))
            if p.is_file() and ".git" not in p.parts and ".build" not in p.parts
        ]


def check_em_dashes(root: Path, files: list[Path] | None = None) -> list[str]:
    """Fail if any tracked .md, .swift, .yml, .yaml, or .py file contains U+2014."""
    violations: list[str] = []
    candidates = files if files is not None else list_tracked_files(root)

    for path in sorted(candidates):
        if path.suffix.lower() not in EM_DASH_EXTENSIONS:
            continue
        rel = path.relative_to(root).as_posix()
        text = path.read_text(encoding="utf-8")
        for lineno, line in enumerate(text.splitlines(), start=1):
            if EM_DASH in line:
                violations.append(
                    f"{rel}:{lineno}: contains Unicode em dash (U+2014); use plain '-' instead"
                )
    return violations


def run_all_checks(root: Path, files: list[Path] | None = None) -> list[str]:
    violations: list[str] = []
    violations.extend(check_yishi_core(root))
    violations.extend(check_yishi_sync(root))
    violations.extend(check_replay_room(root))
    violations.extend(check_yishi_ui(root))
    violations.extend(check_privacy_manifests(root))
    violations.extend(check_em_dashes(root, files=files))
    return violations


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify architecture boundaries and repo guardrails.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root directory (defaults to parent of scripts/).",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()

    violations = run_all_checks(root)
    if violations:
        print("Architecture and guardrail check FAILED:", file=sys.stderr)
        for violation in violations:
            print(f"  - {violation}", file=sys.stderr)
        return 1

    print("Architecture and guardrail checks passed (YishiCore, YishiSync, YishiUI, privacy manifests, em-dash check).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
