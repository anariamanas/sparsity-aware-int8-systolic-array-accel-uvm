"""Independent checks for the signed INT8 matrix reference."""
import random
import unittest

from matmul_model import matmul, wrap_to_int32


class ModelEdges(unittest.TestCase):
    def test_boolean_is_not_an_int8_sample(self):
        for sample in (True, False):
            with self.assertRaises(ValueError):
                matmul([[sample]], [[7]])
            with self.assertRaises(ValueError):
                matmul([[7]], [[sample]])

    def test_malformed_rows(self):
        for bad in ([1], [[1], None], 5, "12", [[], []]):
            with self.subTest(matrix=bad), self.assertRaises(ValueError):
                matmul(bad, [[1]])

    def test_wrap_boundaries(self):
        self.assertEqual(wrap_to_int32(2**31), -(2**31))
        self.assertEqual(wrap_to_int32(-(2**31)-1), 2**31-1)

    def test_rectangular_matrices(self):
        rng = random.Random(19)
        values = [-128, -1, 0, 0, 1, 127]
        for _ in range(100):
            m, k, n = [rng.randint(1, 8) for _ in range(3)]
            a = [rng.choices(values, k=k) for _ in range(m)]
            w = [rng.choices(values, k=n) for _ in range(k)]
            # At most eight products, so the direct sums fit in INT32.
            expected = [[sum(x*y for x, y in zip(row, col)) for col in zip(*w)]
                        for row in a]
            total = m*k*n
            # Count nonzero pairs by inner index, independently of matmul.
            dense_weights = [sum(x != 0 for x in row) for row in w]
            dense_inputs = [sum(x != 0 for x in col) for col in zip(*a)]
            active = sum(x*y for x, y in zip(dense_inputs, dense_weights))
            for mode, executed in [('V0', total), ('V1', m*sum(dense_weights)),
                                   ('V2', active)]:
                result, stats = matmul(a, w, mode)
                self.assertEqual(result, expected)
                self.assertEqual(stats['executed_macs'], executed)
                self.assertEqual(stats['skipped_macs'], total-executed)
