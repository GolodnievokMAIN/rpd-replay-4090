import tempfile
import unittest
from pathlib import Path

from tools.scan import inventory


class ScanTests(unittest.TestCase):
    def test_overlap_priority_and_relative_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            layers = ["HD/natives", "LeonA/set/natives", "LeonPatch/natives"]
            for layer, name, value in zip(layers, ["A", "a", "a"], [b"x", b"y", b"y"]):
                folder = root / layer / "STM"
                folder.mkdir(parents=True)
                (folder / name).write_bytes(value)
            files, overlaps = inventory(root, layers)
            self.assertEqual([x[2] for x in overlaps], ["Review override", "Identical"])
            self.assertEqual(len(files), 1)
            self.assertEqual(files[0][3], r"Source\LeonPatch\natives\STM\a")

    def test_outside_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Source").mkdir()
            (root / "natives").mkdir()
            with self.assertRaises(ValueError):
                inventory(root / "Source", ["../natives"])
