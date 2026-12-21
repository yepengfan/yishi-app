#!/usr/bin/env python3
"""Fail when an Xcode build log reports a warning.

SWIFT_TREAT_WARNINGS_AS_ERRORS covers only the Swift compiler. Build tools such as
appintentsmetadataprocessor and ld print their own warnings, so CI also checks the log.
"""

import re
import sys
from pathlib import Path

WARNING = re.compile(r"(?:^|[:\]] )warning: ")


def warnings(path: Path) -> list[str]:
    with path.open(encoding="utf-8", errors="replace") as log:
        return [line.rstrip("\n") for line in log if WARNING.search(line)]


def main(paths: list[str]) -> int:
    if not paths:
        print("usage: check_build_warnings.py BUILD_LOG...", file=sys.stderr)
        return 2
    found: dict[str, None] = {}
    for name in paths:
        try:
            found.update(dict.fromkeys(warnings(Path(name))))
        except OSError as error:
            print(f"Cannot read build log: {error}", file=sys.stderr)
            return 2
    if found:
        print(f"Build reported {len(found)} warning(s):")
        print("\n".join(found))
        return 1
    print(f"Verified {len(paths)} build log(s) with no warnings.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
