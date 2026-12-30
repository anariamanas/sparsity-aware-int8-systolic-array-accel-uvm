"""
Unit Tests for Golden Reference Model

Verifies:
    1. Mathematical equivalence of V0, V1 and V2.
    2. Matrix dimension mismatch handling.
    3. Invalid sparsity mode handling.
    4. Signed arithmetic and INT32 wraparound.
    5. Zero-skipping MAC statistics.
"""

import unittest

from matmul_model import matmul, wrap_int32


class TestGoldenModel(unittest.TestCase):

    def test_all_modes_produce_same_output(self):
        """
        Verify that V0, V1 and V2 produce identical and
        mathematically correct output matrices.
        """

        A = [
            [1, 0, 3, 4],
            [5, 6, 0, 8],
            [0, 10, 11, 0],
            [13, 0, 15, 16],
        ]

        W = [
            [1, 0, 2, 0],
            [0, 3, 0, 4],
            [5, 0, 6, 0],
            [0, 7, 0, 8],
        ]

        expected = [
            [16, 28, 20, 32],
            [5, 74, 10, 88],
            [55, 30, 66, 40],
            [88, 112, 116, 128],
        ]

        Y_v0, stats_v0 = matmul(A, W, "V0")
        Y_v1, stats_v1 = matmul(A, W, "V1")
        Y_v2, stats_v2 = matmul(A, W, "V2")

        # Verify mathematical correctness
        self.assertEqual(Y_v0, expected)
        self.assertEqual(Y_v1, expected)
        self.assertEqual(Y_v2, expected)

        # Verify equivalence across all modes
        self.assertEqual(Y_v0, Y_v1)
        self.assertEqual(Y_v1, Y_v2)

        # A 4x4 matrix multiplication requires 64 MACs
        self.assertEqual(stats_v0["total_macs"], 64)
        self.assertEqual(stats_v1["total_macs"], 64)
        self.assertEqual(stats_v2["total_macs"], 64)

        # V0 must never skip MAC operations
        self.assertEqual(stats_v0["skipped_macs"], 0)

        # V2 must skip at least as many MACs as V1
        self.assertGreaterEqual(
            stats_v2["skipped_macs"],
            stats_v1["skipped_macs"]
        )

    def test_dimension_mismatch(self):
        """
        Verify that incompatible matrix dimensions are rejected.
        """

        # A is a 2x3 matrix
        A = [
            [1, 2, 3],
            [4, 5, 6],
        ]

        # W is a 2x2 matrix
        W = [
            [1, 2],
            [3, 4],
        ]

        with self.assertRaises(ValueError):
            matmul(A, W, "V0")

    def test_invalid_mode(self):
        """
        Verify that unsupported sparsity modes are rejected.
        """

        A = [
            [1, 2],
            [3, 4],
        ]

        W = [
            [5, 6],
            [7, 8],
        ]

        with self.assertRaises(ValueError):
            matmul(A, W, "V3")

    def test_negative_values(self):
        """
        Verify signed INT8 multiplication, negative accumulation,
        boundary operands and signed INT32 wraparound.
        """

        A = [
            [-1, 2],
            [3, -4],
        ]

        W = [
            [5, -6],
            [-7, 8],
        ]

        expected = [
            [-19, 22],
            [43, -50],
        ]

        for mode in ("V0", "V1", "V2"):

            with self.subTest(mode=mode):

                Y, stats = matmul(A, W, mode)

                self.assertEqual(Y, expected)
                self.assertEqual(stats["total_macs"], 8)
                self.assertEqual(stats["executed_macs"], 8)
                self.assertEqual(stats["skipped_macs"], 0)

        # Signed INT8 boundary values
        boundary_A = [
            [-128, 127],
        ]

        boundary_W = [
            [-128, 127],
            [127, -128],
        ]

        boundary_expected = [
            [32513, -32512],
        ]

        for mode in ("V0", "V1", "V2"):

            with self.subTest(boundary_mode=mode):

                Y, _ = matmul(boundary_A, boundary_W, mode)

                self.assertEqual(Y, boundary_expected)

        # Signed INT32 wraparound behavior
        self.assertEqual(wrap_int32(2147483647), 2147483647)
        self.assertEqual(wrap_int32(-2147483648), -2147483648)
        self.assertEqual(wrap_int32(2147483648), -2147483648)
        self.assertEqual(wrap_int32(-2147483649), 2147483647)

        # Reject values outside signed INT8 range
        with self.assertRaises(ValueError):
            matmul([[128]], [[1]], "V0")

        with self.assertRaises(ValueError):
            matmul([[1]], [[-129]], "V0")

    def test_zero_skipping(self):
        """
        Verify exact MAC operation counts for V0, V1 and V2.
        """

        A = [
            [0, 2],
            [3, 0],
        ]

        W = [
            [0, 4],
            [5, 0],
        ]

        expected = [
            [10, 0],
            [0, 12],
        ]

        Y_v0, stats_v0 = matmul(A, W, "V0")
        Y_v1, stats_v1 = matmul(A, W, "V1")
        Y_v2, stats_v2 = matmul(A, W, "V2")

        # Verify output correctness
        self.assertEqual(Y_v0, expected)
        self.assertEqual(Y_v1, expected)
        self.assertEqual(Y_v2, expected)

        # V0: Dense MAC
        self.assertEqual(stats_v0["total_macs"], 8)
        self.assertEqual(stats_v0["executed_macs"], 8)
        self.assertEqual(stats_v0["skipped_macs"], 0)
        self.assertAlmostEqual(stats_v0["skip_percentage"], 0.0)

        # V1: Weight-zero skipping
        self.assertEqual(stats_v1["total_macs"], 8)
        self.assertEqual(stats_v1["executed_macs"], 4)
        self.assertEqual(stats_v1["skipped_macs"], 4)
        self.assertAlmostEqual(stats_v1["skip_percentage"], 50.0)

        # V2: Weight-zero and activation-zero skipping
        self.assertEqual(stats_v2["total_macs"], 8)
        self.assertEqual(stats_v2["executed_macs"], 2)
        self.assertEqual(stats_v2["skipped_macs"], 6)
        self.assertAlmostEqual(stats_v2["skip_percentage"], 75.0)

        # Verify MAC accounting consistency
        for stats in (stats_v0, stats_v1, stats_v2):

            self.assertEqual(
                stats["total_macs"],
                stats["executed_macs"] + stats["skipped_macs"]
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)