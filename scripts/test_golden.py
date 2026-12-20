
import unittest

from golden import matrix_multiply


class TestGoldenModel(unittest.TestCase):

    def test_all_modes_produce_same_output(self):
        A = [[1, 2, 0, 4]]
        W = [[1, 0], [0, 2], [3, 1], [2, 1]]

        v0, _ = matrix_multiply(A, W, "V0")
        v1, _ = matrix_multiply(A, W, "V1")
        v2, _ = matrix_multiply(A, W, "V2")

        self.assertEqual(v0, v1)
        self.assertEqual(v1, v2)

    def test_negative_values(self):
        A = [[-128, 127]]
        W = [[-128], [127]]

        result, _ = matrix_multiply(A, W, "V0")

        self.assertEqual(result, [[32513]])

    def test_zero_skipping(self):
        A = [[0, 2]]
        W = [[5], [0]]

        _, v0_skips = matrix_multiply(A, W, "V0")
        _, v1_skips = matrix_multiply(A, W, "V1")
        _, v2_skips = matrix_multiply(A, W, "V2")

        self.assertEqual(v0_skips, 0)
        self.assertEqual(v1_skips, 1)
        self.assertEqual(v2_skips, 2)

    def test_invalid_mode(self):
        with self.assertRaises(ValueError):
            matrix_multiply([[1]], [[1]], "V3")

    def test_dimension_mismatch(self):
        with self.assertRaises(ValueError):
            matrix_multiply([[1, 2]], [[1, 2]], "V0")


if __name__ == "__main__":
    unittest.main()
