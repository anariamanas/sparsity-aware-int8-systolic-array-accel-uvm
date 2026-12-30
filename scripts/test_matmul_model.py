"""
=====================================================================
 UNIT TESTS for matmul_model.py
=====================================================================

HOW TO RUN (from the repository root) :

    python3 -m unittest discover -s scripts -p "test_*.py" -v

WHAT IS CHECKED
---------------
 TEST 1 : all three modes give the same answer
 TEST 2 : bad matrix sizes are rejected
 TEST 3 : bad mode names are rejected
 TEST 4 : negative numbers and corner values work
 TEST 5 : skip counting is exactly right
 TEST 6 : empty weight rows are rejected
=====================================================================
"""

import unittest

from matmul_model import matmul, wrap_to_int32


class TestMatmulModel(unittest.TestCase):
    def test_empty_weight_row(self):
        with self.assertRaises(ValueError):
            matmul([[1]], [[]])


    # ---------------------------------------------------------
    # TEST 1 : all three modes must give the same answer
    # ---------------------------------------------------------

    def test_all_modes_produce_same_output(self):

        A = [
            [ 1,  0,  3,  4],
            [ 5,  6,  0,  8],
            [ 0, 10, 11,  0],
            [13,  0, 15, 16],
        ]

        W = [
            [ 1,  0,  2,  0],
            [ 0,  3,  0,  4],
            [ 5,  0,  6,  0],
            [ 0,  7,  0,  8],
        ]

        # Correct answer, computed by hand
        expected = [
            [ 16,  28,  20,  32],
            [  5,  74,  10,  88],
            [ 55,  30,  66,  40],
            [ 88, 112, 116, 128],
        ]

        Y0, s0 = matmul(A, W, "V0")
        Y1, s1 = matmul(A, W, "V1")
        Y2, s2 = matmul(A, W, "V2")

        # Every mode gives the correct matrix
        self.assertEqual(Y0, expected)
        self.assertEqual(Y1, expected)
        self.assertEqual(Y2, expected)

        # Every mode sees the same total work : 4 x 4 x 4 = 64 MACs
        self.assertEqual(s0["total_macs"], 64)
        self.assertEqual(s1["total_macs"], 64)
        self.assertEqual(s2["total_macs"], 64)

        # V0 never skips
        self.assertEqual(s0["skipped_macs"], 0)

        # V1 : W has 8 zeros, each used 4 times -> 32 skips
        self.assertEqual(s1["skipped_macs"], 32)

        # V2 : 32 weight skips + 10 extra activation-only skips = 42
        self.assertEqual(s2["skipped_macs"], 42)

        # V2 always skips at least as much as V1
        self.assertGreaterEqual(s2["skipped_macs"], s1["skipped_macs"])

    # ---------------------------------------------------------
    # TEST 2 : bad matrix sizes must be rejected
    # ---------------------------------------------------------

    def test_dimension_mismatch(self):

        # A is 2x3
        A = [
            [1, 2, 3],
            [4, 5, 6],
        ]

        # W is 2x2  -> columns of A (3) != rows of W (2)
        W = [
            [1, 2],
            [3, 4],
        ]

        self.assertRaises(ValueError, matmul, A, W, "V0")

    # ---------------------------------------------------------
    # TEST 3 : unknown mode names must be rejected
    # ---------------------------------------------------------

    def test_invalid_mode(self):

        A = [[1, 2], [3, 4]]
        W = [[5, 6], [7, 8]]

        self.assertRaises(ValueError, matmul, A, W, "V3")

    # ---------------------------------------------------------
    # TEST 4 : negative numbers, corner values, wrap-around
    # ---------------------------------------------------------

    def test_negative_values(self):

        # --- simple negative multiply ---
        A = [[-1,  2], [ 3, -4]]
        W = [[ 5, -6], [-7,  8]]

        expected = [[-19,  22], [ 43, -50]]

        for mode in ["V0", "V1", "V2"]:
            Y, stats = matmul(A, W, mode)
            self.assertEqual(Y, expected)
            self.assertEqual(stats["executed_macs"], 8)
            self.assertEqual(stats["skipped_macs"], 0)

        # --- INT8 corner values ---
        # (-128 x -128) + (127 x 127) = 16384 + 16129 = 32513
        # (-128 x 127) + (127 x -128) = -16256 - 16256 = -32512
        A = [[-128, 127]]
        W = [[-128, 127], [127, -128]]

        expected = [[32513, -32512]]

        for mode in ["V0", "V1", "V2"]:
            Y, stats = matmul(A, W, mode)
            self.assertEqual(Y, expected)

        # --- INT32 wrap-around ---
        self.assertEqual(wrap_to_int32(2147483647), 2147483647)
        self.assertEqual(wrap_to_int32(-2147483648), -2147483648)
        self.assertEqual(wrap_to_int32(2147483648), -2147483648)
        self.assertEqual(wrap_to_int32(-2147483649), 2147483647)

        # --- values outside INT8 must be rejected ---
        self.assertRaises(ValueError, matmul, [[128]], [[1]], "V0")
        self.assertRaises(ValueError, matmul, [[1]], [[-129]], "V0")

    # ---------------------------------------------------------
    # TEST 5 : exact skip counting for each mode
    # ---------------------------------------------------------

    def test_zero_skipping(self):

        A = [[0, 2], [3, 0]]
        W = [[0, 4], [5, 0]]

        expected = [[10, 0], [0, 12]]

        Y0, s0 = matmul(A, W, "V0")
        Y1, s1 = matmul(A, W, "V1")
        Y2, s2 = matmul(A, W, "V2")

        # All modes give the same answer
        self.assertEqual(Y0, expected)
        self.assertEqual(Y1, expected)
        self.assertEqual(Y2, expected)

        # 2x2x2 = 8 total MACs for every mode
        self.assertEqual(s0["total_macs"], 8)
        self.assertEqual(s1["total_macs"], 8)
        self.assertEqual(s2["total_macs"], 8)

        # V0 : dense, nothing skipped
        self.assertEqual(s0["executed_macs"], 8)
        self.assertEqual(s0["skipped_macs"], 0)

        # V1 : two zero weights, each used twice -> 4 skips (50%)
        self.assertEqual(s1["executed_macs"], 4)
        self.assertEqual(s1["skipped_macs"], 4)
        self.assertEqual(s1["skip_percentage"], 50.0)

        # V2 : only 2 multiplies are useful -> 6 skips (75%)
        self.assertEqual(s2["executed_macs"], 2)
        self.assertEqual(s2["skipped_macs"], 6)
        self.assertEqual(s2["skip_percentage"], 75.0)

        # Counters must always add up
        for stats in [s0, s1, s2]:
            self.assertEqual(
                stats["total_macs"],
                stats["executed_macs"] + stats["skipped_macs"])


if __name__ == "__main__":
    unittest.main(verbosity=2)