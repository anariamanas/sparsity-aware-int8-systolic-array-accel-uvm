# Sparsity-aware INT8 systolic array

This Verilog accelerator computes **Y = A × W** using signed INT8 inputs and signed INT32 partial sums. The same RTL has been simulated as a 4×4 array with 16 processing elements (PEs) and an 8×8 array with 64 PEs. It returns both the completed dot products and their ReLU values.

## How a tile moves through the array

1. **IDLE** — A start pulse latches the mode for the tile.
2. **LOAD** — Send N rows of weights, bottom row first. Each PE holds one weight during computation.
3. **RUN** — Activations move right and partial sums move down. Each PE adds its product to the incoming partial sum. Mark the final activation row with `a_last`.
4. **DRAIN** — The remaining rows leave the pipeline. The final output handshake completes the tile.

A transfer occurs on a rising edge when both valid and ready are high. A blocked output freezes the pipeline. Lane 0 occupies the least significant bits.

| Array mode | When the PE skips multiplication |
|---|---|
| V0 (`00`) | Never for a valid operation |
| V1 (`01`) | Stored weight is zero |
| V2 (`10`) | Stored weight or activation is zero |
| Reserved (`11`) | Array controller selects V0 |

On a skip, the PE drives both multiplier operands to zero and forwards the incoming partial sum. This preserves the numeric result and pipeline schedule. The skip counter measures avoided multiplications. Quantifying the power impact requires a separate power study.

## Run the simulation

From the repository root, use Python 3, GNU Make, Verilator 5.032 and a C++ toolchain. The exhaustive PE target also uses Icarus Verilog and vvp.

```bash
make test N=4
make test N=8
make pe-exhaustive
make demo N=4
```

Open `build/array.vcd` in GTKWave to inspect the demo. Start with the [interview walkthrough](docs/interview.md), then see the [array design](docs/architecture/design.md) and [verification results and coverage commands](docs/reports/results.md).

## Project status

The current design uses native ready/valid ports. Verification uses a Python reference model, self-checking SystemVerilog testbenches and SystemVerilog assertions. APB4, AXI4-Stream wrappers and a UVM environment are planned.

Both sizes met the **100 MHz internal timing target** after out-of-context routing on an Artix-7 XC7A100T. The [timing study](docs/reports/timing.md) compares placement strategies and RTL changes. The [power study](docs/reports/power.md) compares 60 SAIF-based estimates. External I/O timing and board measurements remain open.
