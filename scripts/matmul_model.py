"""
=====================================================================
 MATRIX MULTIPLICATION MODEL
 (Reference model for the Sparsity-Aware INT8 Systolic Array)
=====================================================================

WHAT THIS FILE IS
-----------------
A simple Python program that computes the same math our hardware
will compute. The RTL testbench will compare its output against
this model. If they match, the hardware is correct.

THE MATH
--------
    Y = A x W

    A = activation matrix (INT8 numbers : -128 to +127)
    W = weight matrix     (INT8 numbers : -128 to +127)
    Y = output matrix     (INT32 numbers)

THE THREE HARDWARE MODES
------------------------
    "V0" : dense mode      -> always multiply
    "V1" : weight skipping -> skip the multiply if weight is 0
    "V2" : full skipping   -> skip if weight is 0 OR activation is 0

THE SPARSITY IDEA
-----------------
    5 x 0 = 0
    0 x 7 = 0
    0 x 0 = 0

A multiply with a zero operand adds nothing to the answer.
So the hardware can SKIP those multiplies to reduce switching
activity, which reduces dynamic power.

All three modes MUST produce exactly the same matrix Y.
Skipping saves work. It never changes the math.
=====================================================================
"""


# ---------------------------------------------------------------
# STEP 1 : Number limits (same limits as the hardware registers)
# ---------------------------------------------------------------

INT8_MIN = -128          # smallest INT8
INT8_MAX = 127           # largest  INT8

INT32_MIN = -2147483648  # -2^31
INT32_MAX = 2147483647   #  2^31 - 1

MODES = ["V0", "V1", "V2"]


# ---------------------------------------------------------------
# STEP 2 : INT32 wrap-around (copies hardware overflow behavior)
# ---------------------------------------------------------------

def wrap_to_int32(value):
    """
    A 32-bit hardware register cannot hold numbers past INT32_MAX.
    If the math goes past the limit, the register wraps around.

    Example:
        wrap_to_int32(2147483648)  ->  -2147483648
    """

    # Keep only the lowest 32 bits (like a real register does)
    value = value & 0xFFFFFFFF

    # If bit 31 is set, the number is negative in two's complement
    if value >= 0x80000000:
        value = value - 0x100000000

    return value


# ---------------------------------------------------------------
# STEP 3 : Check the input matrices are valid
# ---------------------------------------------------------------

def check_matrix(matrix, name):
    """
    Makes sure a matrix is valid:
      - not empty
      - every row has the same length
      - every value is an integer inside the INT8 range

    If something is wrong, raise an error.
    """

    # Check whether the input is a matrix
    if not isinstance(matrix, (list, tuple)):
        raise ValueError(name + " must be a list or tuple of rows")

    # Check whether each row is valid
    for i, row in enumerate(matrix):
        if not isinstance(row, (list, tuple)):
            raise ValueError(
                name + " row " + str(i) +
                " must be a list or tuple")

    if not matrix:
        raise ValueError(name + " is empty")

    rows = len(matrix)
    cols = len(matrix[0])
    if cols == 0:
        raise ValueError(name + " must have at least one column")

    for i in range(rows):
        if len(matrix[i]) != cols:
            raise ValueError(
                name + " : row " + str(i) +
                " has a different length than row 0")

        for j in range(cols):
            value = matrix[i][j]

            if isinstance(value, bool) or not isinstance(value, int):
                raise ValueError(
                    name + " : value at [" + str(i) + "][" + str(j) +
                    "] is not an integer")

            if value < INT8_MIN or value > INT8_MAX:
                raise ValueError(
                    name + " : value " + str(value) +
                    " is outside INT8 range (-128 to +127)")


# ---------------------------------------------------------------
# STEP 4 : Should this one multiply be skipped?
# ---------------------------------------------------------------

def should_skip(activation, weight, mode):
    """
    Returns True if the hardware can skip this multiply.
    """

    if mode == "V0":
        return False                          # dense : never skip

    if mode == "V1":
        return weight == 0                    # skip zero weights

    if mode == "V2":
        return weight == 0 or activation == 0 # skip both kinds

    raise ValueError("Unknown mode : " + str(mode))


# ---------------------------------------------------------------
# STEP 5 : The main matrix multiplication
# ---------------------------------------------------------------

def matmul(A, W, mode="V0"):
    """
    Computes  Y = A x W  and counts the skipped multiplies.

    Returns:
        Y     : the output matrix (list of lists)
        stats : a dictionary of counters
    """

    # ---- 5a. Check the inputs ----
    if mode not in MODES:
        raise ValueError("Unknown mode : " + str(mode))

    check_matrix(A, "A")
    check_matrix(W, "W")

    # ---- 5b. Matrix sizes ----
    # A is (M x K), W is (K x N)
    M = len(A)
    K = len(A[0])
    N = len(W[0])

    # Rule of matrix multiplication:
    # columns of A must equal rows of W
    if K != len(W):
        raise ValueError(
            "Cannot multiply : A is " + str(M) + "x" + str(K) +
            " but W is " + str(len(W)) + "x" + str(N))

    # ---- 5c. Counters ----
    total_macs = 0
    executed_macs = 0
    skipped_macs = 0

    # ---- 5d. Y starts as all zeros (size M x N) ----
    Y = []
    for i in range(M):
        row = []
        for j in range(N):
            row.append(0)
        Y.append(row)

    # ---- 5e. The triple loop : the heart of the operation ----
    for i in range(M):            # every row    of A
        for j in range(N):        # every column of W

            acc = 0               # one output element = running sum

            for k in range(K):    # multiply and add, K times

                a = A[i][k]       # one activation
                w = W[k][j]       # one weight

                total_macs = total_macs + 1

                # Sparsity check : can we skip this multiply?
                if should_skip(a, w, mode):
                    skipped_macs = skipped_macs + 1
                    continue      # jump over the multiply

                # Normal path : multiply, add, wrap to INT32
                acc = wrap_to_int32(acc + a * w)
                executed_macs = executed_macs + 1

            Y[i][j] = acc

    # ---- 5f. Skip percentage ----
    if total_macs > 0:
        skip_percentage = round(100.0 * skipped_macs / total_macs, 2)
    else:
        skip_percentage = 0.0

    stats = {
        "total_macs": total_macs,
        "executed_macs": executed_macs,
        "skipped_macs": skipped_macs,
        "skip_percentage": skip_percentage,
    }

    return Y, stats


# ---------------------------------------------------------------
# STEP 6 : Small helper to print a matrix nicely
# ---------------------------------------------------------------

def print_matrix(matrix, name):
    """Print a matrix row by row, aligned in columns."""

    print("")
    print(name + " =")

    for row in matrix:
        line = ""
        for value in row:
            line = line + " " + str(value).rjust(6)
        print(line)


# ---------------------------------------------------------------
# STEP 7 : Demo run when executed directly
#          python3 scripts/matmul_model.py
# ---------------------------------------------------------------

if __name__ == "__main__":

    # A 4x4 activation matrix with some zeros
    A = [
        [ 1,  0,  3,  4],
        [ 5,  6,  0,  8],
        [ 0, 10, 11,  0],
        [13,  0, 15, 16],
    ]

    # A 4x4 weight matrix with some zeros
    W = [
        [ 1,  0,  2,  0],
        [ 0,  3,  0,  4],
        [ 5,  0,  6,  0],
        [ 0,  7,  0,  8],
    ]

    print_matrix(A, "A (activations)")
    print_matrix(W, "W (weights)")

    results = {}

    for mode in MODES:

        Y, stats = matmul(A, W, mode)
        results[mode] = Y

        print("")
        print("Mode " + mode + " :")
        print_matrix(Y, "Y = A x W")

        print("  total MACs    : " + str(stats["total_macs"]))
        print("  executed MACs : " + str(stats["executed_macs"]))
        print("  skipped MACs  : " + str(stats["skipped_macs"]))
        print("  skip percent  : " + str(stats["skip_percentage"]) + "%")

    # Final check : all three answers must be identical
    print("")

    if results["V0"] == results["V1"] == results["V2"]:
        print("PASS : V0, V1 and V2 give the same result")
    else:
        print("FAIL : the modes disagree!")