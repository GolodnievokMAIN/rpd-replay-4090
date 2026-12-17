import unittest

from tools.purpose import decode, encode, merge, prune, sample


class PurposeTests(unittest.TestCase):
    def test_both_table_layouts(self):
        for offset in (52, 56):
            data = encode(sample(), offset)
            self.assertEqual(decode(data), (sample(), offset))

    def test_shared_reference_survives_pruning(self):
        nodes = prune(sample(), {1})
        self.assertEqual(len(nodes), 4)
        self.assertEqual(nodes[2][1][4], 1)
        self.assertEqual(nodes[-1][1][0], [2])
        self.assertEqual(decode(encode(nodes, 52))[0], nodes)

    def test_dangling_reference(self):
        nodes = sample()
        nodes[-1][1][0] = [999]
        with self.assertRaisesRegex(ValueError, "reference"):
            decode(encode(nodes, 52))

    def test_reject_invalid_data(self):
        data = encode(sample(), 52)
        for invalid in (
            data[:-1],
            data + b"X",
            b"Z" + data[1:],
            data[:112] + b"\xff" * 4 + data[116:],
        ):
            with self.assertRaises(ValueError):
                decode(invalid)

    def test_unknown_mod_versions_fail_closed(self):
        with self.assertRaisesRegex(ValueError, "unsupported input"):
            merge(encode(sample(), 52), b"")

    def test_bad_crc_and_wrong_type(self):
        blob = bytearray(encode(sample(), 52))
        blob[112] ^= 1
        with self.assertRaisesRegex(ValueError, "CRC"):
            decode(blob)
        graph = sample()
        graph[-1][1][0][0] = 1
        with self.assertRaisesRegex(ValueError, "reference"):
            decode(encode(graph, 52))

    def test_every_truncation(self):
        blob = encode(sample(), 56)
        for i in range(len(blob)):
            with self.subTest(i=i), self.assertRaises(ValueError):
                decode(blob[:i])

    def test_utf16_padding_and_unreachable_activity(self):
        graph = sample()
        graph[1][1][4] = [
            (word + "\0").encode("utf-16-le") for word in ("цель", "𐐀A", "")
        ]
        self.assertEqual(decode(encode(graph, 56))[0], graph)
        self.assertEqual(prune(graph, {1, 2}), [(0, []), (7, [[], [], 0])])
        self.assertEqual(len(graph[-1][1][0]), 2)
        with self.assertRaisesRegex(ValueError, "out of range"):
            prune(graph, {3})
