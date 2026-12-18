"""Check local links in the product READMEs and top-level documentation."""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKER = ROOT / "scripts" / "check_documentation_links.py"


def run_checker(root: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(CHECKER), str(root)],
        capture_output=True,
        text=True,
        check=False,
    )


class DocumentationLinksTests(unittest.TestCase):
    def test_repository_links_exist(self) -> None:
        result = run_checker(ROOT)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_reports_broken_markdown_and_picture_links(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            docs = root / "docs"
            docs.mkdir()
            (root / "README.md").write_text(
                "[Guide](docs/guide.md#usage)\n"
                "[Missing document](docs/missing.md)\n"
                "![Missing diagram](docs/diagram.png \"Diagram\")\n"
                "<picture>\n"
                '  <source srcset="docs/light.png 1x, docs/dark.png 2x">\n'
                '  <img src="docs/fallback.png" alt="Demo">\n'
                "</picture>\n",
                encoding="utf-8",
            )
            (root / "README.zh-Hans.md").write_text(
                '<a href="README.md">English</a>\n[缺失][reference]\n'
                "[reference]: docs/reference.md\n",
                encoding="utf-8",
            )
            (docs / "guide.md").write_text(
                "## Usage\n[README](../README.md)\n"
                "[Link with spaces](<../with spaces.md>)\n"
                "[Encoded space](../with%20spaces.md)\n"
                "[Example](https://example.com/no-local-file.md)\n"
                "[Section](#usage)\n"
                "`[Ignore this](inline-example.md)`\n"
                "```md\n[Ignore this](fenced-example.md)\n```\n"
                "<!-- [Ignore this](comment-example.md) -->\n",
                encoding="utf-8",
            )
            (root / "with spaces.md").touch()
            (docs / "light.png").touch()

            result = run_checker(root)

            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertEqual(
                result.stdout.splitlines(),
                [
                    "README.md:2: missing local target docs/missing.md",
                    "README.md:3: missing local target docs/diagram.png",
                    "README.md:5: missing local target docs/dark.png",
                    "README.md:6: missing local target docs/fallback.png",
                    "README.zh-Hans.md:3: missing local target docs/reference.md",
                ],
            )
