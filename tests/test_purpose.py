import unittest

from tools.purpose import decode, encode, merge, prune


def sample():
    # Two distinct objectives sharing one activity, with no game data.
    activity = [b'\0\0'] * 4 + [[], [], [], b'\0']
    nodes = [(0, []), (1, activity)]
    for seed in (1, 2):
        nodes.append((3, [bytes([seed])*16, [], [], [], 1, 0, seed]))
    return nodes + [(7, [[2, 3], [], 0])]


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
        with self.assertRaisesRegex(ValueError, 'reference'):
            decode(encode(nodes, 52))

    def test_reject_invalid_data(self):
        data = encode(sample(), 52)
        for invalid in (data[:-1], data+b'X', b'Z'+data[1:],
                        data[:112]+b'\xff'*4+data[116:]):
            with self.assertRaises(ValueError):
                decode(invalid)

    def test_unknown_mod_versions_fail_closed(self):
        with self.assertRaisesRegex(ValueError, 'unsupported input'):
            merge(encode(sample(), 52), b'')
