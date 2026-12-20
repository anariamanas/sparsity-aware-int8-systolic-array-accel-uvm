
"""
Python Golden Reference Model
Sparsity-Aware INT8 Systolic Array Accelerator

Supported modes:
    V0: Dense MAC
    V1: Weight-zero skipping
    V2: Weight and activation-zero skipping
"""

INT8_MIN = -128
INT8_MAX = 127

INT32_MIN = -(2**31)
INT32_MAX = (2**31) - 1


def validate_matrix(matrix, name):
    """Validate a non-empty rectangular matrix."""
    if not isinstance(matrix, list) or not matrix:
        raise ValueError(f"{name} must be a non-empty list")

    if not all(isinstance(row, list) and row for row in matrix):
        raise ValueError(f"{name} must contain non-empty rows")

    width = len(matrix[0])

    if any(len(row) != width for row in matrix):
        raise ValueError(f"{name} must be rectangular")

    for row in matrix:
        for value in row:
            if not isinstance(value, int) or isinstance(value, bool):
                raise ValueError(f"{name} must contain integers")
            if not INT8_MIN <= value <= INT8_MAX:
                raise ValueError(f"{name} values must be signed INT8")

    return len(matrix), width


def signed_int32(value):
    """Apply 32-bit two's-complement wraparound."""
    value &= 0xFFFFFFFF

    if value >= 0x80000000:
        value -= 0x100000000

    return value


def matrix_multiply(A, W, mode="V0"):
    """
    Calculate Y = A x W.

    A: M x K signed INT8 activation matrix
    W: K x N signed INT8 weight matrix

    Returns:
        Y: M x N signed INT32 result matrix
        skip_count: Number of skipped MAC operations
    """

    valid_modes = ("V0", "V1", "V2")

    if mode not in valid_modes:
        raise ValueError(f"Invalid mode: {mode}")

    m, k = validate_matrix(A, "A")
    w_rows, n = validate_matrix(W, "W")

    if k != w_rows:
        raise ValueError("A columns must equal W rows")

    Y = [[0 for _ in range(n)] for _ in range(m)]
    skip_count = 0

    for i in range(m):
        for j in range(n):

            accumulator = 0

            for p in range(k):
                activation = A[i][p]
                weight = W[p][j]

                skip_mac = False

                if mode == "V1":
                    skip_mac = (weight == 0)

                elif mode == "V2":
                    skip_mac = (weight == 0 or activation == 0)

                if skip_mac:
                    skip_count += 1
                    continue

                product = activation * weight

                accumulator = signed_int32(
                    accumulator + product
                )

            Y[i][j] = accumulator

    return Y, skip_count


if __name__ == "__main__":

    A = [
        [1, 2, 0, 4],
        [5, 0, 7, 8],
        [1, 1, 1, 1],
        [-2, 3, 4, 0]
    ]

    W = [
        [1, 0, 2, 1],
        [0, 2, 1, 3],
        [3, 1, 0, 2],
        [2, 1, 4, 0]
    ]

    for mode in ("V0", "V1", "V2"):
        result, skips = matrix_multiply(A, W, mode)

        print(f"\n{mode} Results:")
        for row in result:
            print(row)

        print(f"Skipped MAC operations: {skips}")
