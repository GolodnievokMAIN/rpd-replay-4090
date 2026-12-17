"""Check portable links and static assets without network access."""

import re
import unittest
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]


class DocumentationTests(unittest.TestCase):
    def test_relative_links(self) -> None:
        pages = list(ROOT.glob("*.md")) + list((ROOT / "docs").glob("*.md"))
        for page in pages:
            for target in re.findall(r"\]\(([^)]+)\)", page.read_text("utf8")):
                if target.startswith(("https://", "#")):
                    continue
                file = page.parent / target.split("#")[0]
                self.assertTrue(file.exists(), f"{page.name} -> {target}")

    def test_static_artwork(self) -> None:
        for name in ("banner", "demo", "benchmark"):
            root = ElementTree.parse(ROOT / "assets" / f"{name}.svg").getroot()
            self.assertIn("viewBox", root.attrib)
            self.assertFalse(root.findall(".//{*}script"))
