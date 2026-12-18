#!/usr/bin/env python3
"""Check repository-relative targets in the READMEs and docs/*.md."""

import re
import sys
from html import unescape
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
HIDDEN = re.compile(r"<!--.*?-->|(`+)(?!`).*?(?<!`)\1(?!`)", re.DOTALL)
DESTINATION = r"<([^>\n]+)>|((?:\\[^\n]|[^\s()<>\\]|\([^()\n]*\))+)"
LINKS = re.compile(
    rf"(?:(?<!\\)\]\([ \t\n]*|^ {{0,3}}\[(?!\^)[^\]\n]+\]:[ \t]*(?:\n[ \t]*)?)"
    rf"(?:{DESTINATION})(?=\s|\)|$)",
    re.MULTILINE,
)


class HTMLLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.targets = []

    def handle_starttag(self, tag, attrs):
        line, _ = self.getpos()
        for name, value in attrs:
            if not value:
                continue
            if (tag, name) in {("a", "href"), ("img", "src"), ("source", "src")}:
                self.targets.append((line, value))
            if tag in {"img", "source"} and name == "srcset":
                for candidate in value.split(","):
                    parts = candidate.split()
                    if parts:
                        self.targets.append((line, parts[0]))


def without_code(markdown):
    """Keep line numbers while hiding fenced code, inline code and HTML comments."""
    visible = []
    fence = ""
    for line in markdown.splitlines(keepends=True):
        marker = FENCE.match(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            visible.append("\n")
        elif marker:
            fence = marker[1]
            visible.append("\n")
        else:
            visible.append(line)
    return HIDDEN.sub(lambda match: "\n" * match[0].count("\n") or " ", "".join(visible))


def check(root):
    documents = [root / "README.md", root / "README.zh-Hans.md", *sorted((root / "docs").glob("*.md"))]
    errors = []
    count = 0
    for document in documents:
        name = document.relative_to(root)
        if not document.is_file():
            errors.append(f"{name}: document is missing")
            continue
        markdown = without_code(document.read_text(encoding="utf-8"))
        html = HTMLLinks()
        html.feed(markdown)
        targets = html.targets
        for match in LINKS.finditer(markdown):
            target = re.sub(r"\\([^\w\s])", r"\1", match[1] or match[2])
            targets.append((markdown.count("\n", 0, match.start()) + 1, unescape(target)))
        for line, target in sorted(targets):
            url = urlsplit(target)
            if url.scheme or url.netloc or not url.path or url.path.startswith("/"):
                continue
            count += 1
            if not (document.parent / unquote(url.path)).exists():
                errors.append(f"{name}:{line}: missing local target {target}")
    if errors:
        print("\n".join(errors))
        return 1
    print(f"Checked {count} local links and image paths in {len(documents)} documents.")
    return 0


if __name__ == "__main__":
    sys.exit(check(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT))
