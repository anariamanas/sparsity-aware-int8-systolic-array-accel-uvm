# Sparsity-aware INT8 systolic array

This Verilog accelerator computes **Y = A × W** using signed INT8 inputs and signed INT32 partial sums. The same RTL has been simulated as a 4×4 array with 16 processing elements (PEs) and an 8×8 array with 64 PEs. The array computes raw and ReLU results. The integrated accelerator streams the result selected by the APB4 configuration.

## How a tile moves through the array core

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

On a skip, the PE drives both multiplier operands to zero and forwards the incoming partial sum. This preserves the numeric result and pipeline schedule. The skip counter measures avoided multiplications. The [power study](docs/reports/power.md) compares the estimated dynamic power of the three modes.

## Run the simulation

From the repository root, use Python 3, GNU Make, Verilator 5.032 and a C++ toolchain. The exhaustive PE target also uses Icarus Verilog and vvp.

```bash
make test N=4
make test N=8
make pe-exhaustive
make demo N=4
```

Open `build/array.vcd` in GTKWave to inspect the demo. Start with the [interview walkthrough](docs/interview.md), then see the [array design](docs/architecture/design.md) and [verification results and coverage commands](docs/reports/results.md).

## Full simulation regression

With the tools above and Vivado XSim on PATH, run from the repository root

```bash
make regression
```

This runs the Python, PE, array, reset, APB4, AXI4-Stream and integrated tests,
collects PE and array code coverage, and runs the UVM suite with seeds 42 and
2027. It checks the five functional coverage plans separately for each size.
Code coverage is reported without a percentage threshold.

Each invocation builds from a fresh copy of the working tree's simulation
sources. The printed directory under `results/regression/` contains the Git
revision and status, stage logs, coverage reports and `summary.txt`. Temporary
builds are removed on exit. FPGA implementation and power analysis run separately.

## Project status

The [integrated accelerator](docs/specification/top.md) connects [APB4 registers](docs/specification/apb.md) to [AXI4-Stream](docs/specification/axis.md) weight, activation and result interfaces. The APB4 interface rejects reserved mode 3. Verification includes a Python reference model, self-checking SystemVerilog testbenches, assertions and a UVM 1.2 environment with register prediction, an independent scoreboard and [functional coverage](docs/reports/uvm_coverage.md).

Both integrated sizes met the **100 MHz internal timing target** after out-of-context routing on an Artix-7 XC7A100T. The [timing study](docs/reports/timing.md) reports the integrated accelerator and standalone array separately. The [60 SAIF-based power estimates](docs/reports/power.md) cover the array core. External I/O timing and board measurements remain open.
