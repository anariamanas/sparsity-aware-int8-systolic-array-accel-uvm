"""
Golden Reference Model
Sparsity-Aware INT8 Systolic Array AI Accelerator

This module implements a mathematical reference model for
signed INT8 matrix multiplication with signed INT32 accumulation.

Supported modes:
    V0 : Dense MAC
    V1 : Weight-zero skipping
    V2 : Weight-zero and activation-zero skipping

This is a mathematical model, not a cycle-accurate RTL model.
"""


INT8_MIN = -128
INT8_MAX = 127

INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1

VALID_MODES = ("V0", "V1", "V2")


def wrap_int32(value):
    """
    Convert an integer to signed INT32 using two's-complement
    wraparound, matching hardware overflow behavior.
    """

    value = value & 0xFFFFFFFF

    if value >= 0x80000000:
        value -= 0x100000000

    return value


def validate_matrix(matrix, name):
    """
    Validate matrix dimensions and signed INT8 operand values.
    """

    if not isinstance(matrix, list) or not matrix:
        raise ValueError(f"{name} must be a non-empty matrix")

    if not isinstance(matrix[0], list) or not matrix[0]:
        raise ValueError(f"{name} must contain non-empty rows")

    num_cols = len(matrix[0])

    for row in matrix:

        if not isinstance(row, list) or len(row) != num_cols:
            raise ValueError(
                f"{name} must have consistent row lengths"
            )

        for value in row:

            if type(value) is not int:
                raise ValueError(
                    f"{name} must contain integer values"
                )

            if not INT8_MIN <= value <= INT8_MAX:
                raise ValueError(
                    f"{name} value {value} is outside signed INT8 range"
                )


def should_skip(activation, weight, mode):
    """
    Determine whether a MAC operation should be skipped.
    """

    if mode == "V0":
        return False

    if mode == "V1":
        return weight == 0

    if mode == "V2":
        return weight == 0 or activation == 0

    raise ValueError(f"Invalid sparsity mode: {mode}")


def matmul(A, W, mode="V0"):
    """
    Perform sparsity-aware matrix multiplication.

    Mathematical operation:
        Y = A x W

        Y[i][j] = sum(A[i][k] * W[k][j])

    Parameters
    ----------
    A : list of lists
        Signed INT8 activation matrix of size M x K.

    W : list of lists
        Signed INT8 weight matrix of size K x N.

    mode : str
        V0 : Dense MAC.
        V1 : Weight-zero skipping.
        V2 : Weight-zero and activation-zero skipping.

    Returns
    -------
    Y : list of lists
        Signed INT32 output matrix of size M x N.

    stats : dict
        Total, executed and skipped MAC operation counts.
    """

    # Validate sparsity mode
    if mode not in VALID_MODES:
        raise ValueError(f"Invalid sparsity mode: {mode}")

    # Validate input matrices
    validate_matrix(A, "Activation matrix")
    validate_matrix(W, "Weight matrix")

    # Matrix dimensions
    M = len(A)
    K = len(A[0])
    N = len(W[0])

    # Check matrix multiplication compatibility
    if K != len(W):
        raise ValueError(
            "Matrix dimension mismatch: "
            "columns of A must equal rows of W"
        )

    # Initialize output matrix
    Y = [[0 for _ in range(N)] for _ in range(M)]

    # Initialize MAC counters
    total_macs = 0
    executed_macs = 0
    skipped_macs = 0

    # Matrix multiplication
    for i in range(M):
        for j in range(N):

            acc = 0

            for k in range(K):

                activation = A[i][k]
                weight = W[k][j]

                total_macs += 1

                # Sparsity-aware MAC gating
                if should_skip(activation, weight, mode):
                    skipped_macs += 1
                    continue

                # Signed INT8 x INT8 multiplication
                product = activation * weight

                # Signed INT32 accumulation with wraparound
                acc = wrap_int32(acc + product)

                executed_macs += 1

            # Store final accumulated result
            Y[i][j] = acc

    # MAC operation statistics
    stats = {
        "total_macs": total_macs,
        "executed_macs": executed_macs,
        "skipped_macs": skipped_macs,
        "skip_percentage": (
            100.0 * skipped_macs / total_macs
            if total_macs else 0.0
        ),
    }

    return Y, stats


def print_matrix(matrix, name):
    """
    Print a matrix in a readable format.
    """

    print(f"\n{name}:")

    for row in matrix:
        print(" ".join(f"{value:8d}" for value in row))


if __name__ == "__main__":

    # Example 4x4 signed INT8 activation matrix
    A = [
        [1, 0, 3, 4],
        [5, 6, 0, 8],
        [0, 10, 11, 0],
        [13, 0, 15, 16],
    ]

    # Example 4x4 signed INT8 weight matrix
    W = [
        [1, 0, 2, 0],
        [0, 3, 0, 4],
        [5, 0, 6, 0],
        [0, 7, 0, 8],
    ]

    print("=" * 60)
    print("Sparsity-Aware INT8 Accelerator Golden Model")
    print("=" * 60)

    print_matrix(A, "Activation Matrix A")
    print_matrix(W, "Weight Matrix W")

    results = {}

    for mode in VALID_MODES:

        Y, stats = matmul(A, W, mode)

        results[mode] = Y

        print("\n" + "=" * 60)
        print(f"Operating Mode: {mode}")
        print("=" * 60)

        print_matrix(Y, "Output Matrix Y")

        print("\nMAC Statistics")
        print(f"Total MACs      : {stats['total_macs']}")
        print(f"Executed MACs   : {stats['executed_macs']}")
        print(f"Skipped MACs    : {stats['skipped_macs']}")
        print(f"Skip Percentage : {stats['skip_percentage']:.2f}%")

    print("\n" + "=" * 60)

    if results["V0"] == results["V1"] == results["V2"]:
        print("PASS: All modes produce identical mathematical results.")
    else:
        print("FAIL: Output mismatch between sparsity modes.")

    print("=" * 60)
