"""Synthetic data only. The optional REasy checkout stays outside CI."""

import copy
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools import localize as loc


class Synthetic:
    def __init__(self):
        self.useLanguages = [6, 9, 1]
        self.header = {"version": 17, "messageCount": 2}
        self.messageTbl = [16, 80]
        self.userParamNames = []
        self.userParamTypes = []
        self.entries = [
            {"name": "z", "uuid": "f", "content": ["", "other", "example"]},
            {"name": "a", "uuid": "a", "content": ["", "", ""]},
        ]

    def _update_strings(self):
        self.data = json.dumps(vars(self)).encode()

    def _encrypt(self):
        return self.data

    @staticmethod
    def read(raw):
        msg = Synthetic()
        vars(msg).update(json.loads(raw))
        return msg


class TextTests(unittest.TestCase):
    def test_fill_only_requested_language_and_cell(self):
        msg = Synthetic.read(
            loc.serialize(Synthetic(), {"z": "Пример"}, Synthetic.read)
        )
        self.assertEqual(msg.entries[0]["content"], ["Пример", "other", "example"])
        self.assertEqual(msg.entries[1], Synthetic().entries[1])

    def test_bad_round_trip(self):
        def read_bad(data):
            msg = Synthetic.read(data)
            msg.entries[0]["content"][1] = "changed"
            return msg

        with self.assertRaisesRegex(ValueError, "round-trip"):
            loc.serialize(Synthetic(), {"z": "Пример"}, read_bad)

    def test_reject_reorder_even_without_data_loss(self):
        def read_bad(data):
            msg = Synthetic.read(data)
            msg.entries.reverse()
            return msg

        with self.assertRaisesRegex(ValueError, "round-trip"):
            loc.serialize(Synthetic(), {"z": "Пример"}, read_bad)

    def test_keep_intentional_blanks_and_controls(self):
        for english in ("", "-", " ", "#Rejected#"):
            with self.subTest(english=english), self.assertRaises(ValueError):
                loc.check_text(english, "", "Тест")
        self.assertEqual(loc.check_text("<END>", "", "<END>"), "<END>")
        self.assertEqual(
            loc.check_text("<X>test</X>", "", "<X>Тест</X>"), "<X>Тест</X>"
        )
        for new in (
            "test",
            "брак\x00",
            "брак\ufffd",
            "<Y>Тест</X>",
            "<X>Тест",
            "<X>Тест</X>>",
        ):
            with self.subTest(new=new), self.assertRaises(ValueError):
                loc.check_text("<X>test</X>", "", new)

    def test_page_repair_cannot_retime_or_change_later_lines(self):
        prefix = "<TIME 0,1><TIME 1,2><TIME 2,3>"
        before = prefix + "Один<PAGE>Три"
        repaired = prefix + "Один<PAGE>Два<PAGE>Три"
        edit = {"insert_page": 1, "text": repaired}
        self.assertEqual(loc.check_text(before, before, edit), repaired)
        for text in (
            before,
            repaired.replace("Три", "Иное"),
            repaired.replace("2,3", "2,4"),
            repaired.replace("Два", " "),
        ):
            with self.subTest(text=text), self.assertRaises(ValueError):
                loc.check_text(before, before, dict(edit, text=text))
        with self.assertRaises(ValueError):
            loc.check_text(before, before, repaired)
        with self.assertRaises(ValueError):
            loc.check_text(repaired, repaired, edit)

    def test_report_does_not_expose_text(self):
        stock, source = Synthetic(), Synthetic()
        source.entries[0]["content"][2] = "something new"
        stats = loc.audit(stock, source)
        self.assertEqual((stats["missing_ru"], stats["changed_en"]), (1, 1))
        self.assertNotIn("something", str(stats))

    def test_duplicate_private_keys_and_escape(self):
        with self.assertRaises(ValueError):
            json.loads('{"x":"1","x":"2"}', object_pairs_hook=loc.unique)
        with tempfile.TemporaryDirectory() as t:
            for path in (
                "../x",
                r"\foo",
                r"c:\test",
                r"file:stream",
                r"c:foo",
                r"foo\.. \x",
            ):
                with self.subTest(path=path), self.assertRaises(ValueError):
                    loc.confined(Path(t), path)

    def test_metadata_coverage(self):
        rows = loc.ledger_rows(loc.DEFAULT)
        self.assertEqual(len(rows), 29)
        self.assertEqual(sum(int(r["Entries"]) for r in rows), 9057)
        self.assertEqual(sum(int(r["Edits"]) for r in rows), 38)
        self.assertEqual(sum(bool(r["RussianHash"]) for r in rows), 25)
        self.assertEqual({r["Mod"] for r in rows}, loc.LAYERS)
        for row in rows:
            self.assertNotEqual(row["RussianHash"], row["Hash"])

    def test_pin_before_write_and_never_overwrite(self):
        with (
            tempfile.TemporaryDirectory() as t,
            patch.object(loc, "read_msg", Synthetic.read),
        ):
            root = Path(t)
            raw = b"{}"
            (root / "input").write_bytes(raw)
            row = dict(
                Mod="Opening",
                Path="synthetic.msg.17",
                File="input",
                Entries=2,
                Edits=1,
                Hash=loc.sha(raw),
                RussianHash="0" * 64,
            )
            catalog = {"Opening": {"synthetic": {"z": "Пример"}}}
            out = root / "out"
            with patch.object(loc, "serialize", return_value=b"replacement"):
                with self.assertRaisesRegex(ValueError, "output mismatch"):
                    loc.process(root, [row], catalog, output=out)
                self.assertFalse(out.exists())
                good = copy.deepcopy(row)
                good["RussianHash"] = loc.sha(b"replacement")
                loc.process(root, [good], catalog, output=out)
                with self.assertRaisesRegex(ValueError, "new directory"):
                    loc.process(root, [good], catalog, output=out)
                (root / "input").write_bytes(b"other")
                with self.assertRaisesRegex(ValueError, "source mismatch"):
                    loc.process(root, [good], catalog, output=root / "second")
                self.assertFalse((root / "second").exists())
