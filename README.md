# Sparsity-aware INT8 systolic array accelerator

A parameterized Verilog-2001 accelerator computes **Y = A × W** using signed INT8 operands and INT32 accumulation. APB4 selects the sparsity mode and optional ReLU. Three AXI4-Stream channels carry weights, activations and results.

[Run the demo](#quick-start) · [Architecture](#architecture) · [UVM verification](#uvm-verification) · [Full results](docs/reports/results.md)

| Integrated accelerator | 4×4 | 8×8 |
|---|---:|---:|
| Processing elements | 16 | 64 |
| Input bits per weight or activation beat | 32 | 64 |
| Output bits per result beat | 128 | 256 |
| Routed setup / hold slack at 100 MHz | +0.185 / +0.050 ns | +0.271 / +0.042 ns |
| Slice LUTs / registers | 1,803 / 1,026 | 8,252 / 3,461 |
| DSPs / block RAM tiles | 0 / 0 | 0 / 0 |
| End-to-end jobs completed in the top-level testbench | 1,334 | 1,334 |

Both sizes met the 10 ns clock constraint after out-of-context routing in Vivado 2026.2 on an Artix-7 `xc7a100tcsg324-1`. The [timing report](docs/reports/timing.md) covers internal paths. External I/O timing and board measurements remain open.

## Quick start

From the repository root, use Python 3, GNU Make, Verilator 5.032 and a C++ toolchain. The demo runs the 4×4 core and writes a waveform. GTKWave is optional.

```bash
make demo N=4
gtkwave build/array.vcd
```

Inspect `y_valid`, `y_ready`, `result` and `y_last`. When the receiver stalls, the core must hold the same result until the transfer completes.

See the [GTKWave walkthrough](docs/waveforms/README.md) for four saved layouts, a signed MAC example and an annotated interrupt timing diagram.

```bash
make test N=4
make test N=8
make -f Makefile.top top-test
```

## Repository guide

| Directory | Where to start |
|---|---|
| [rtl/](rtl/) | Follow [accelerator_top](rtl/top/accelerator_top.v) into the APB4 controller and streaming datapath. The [processing element](rtl/processing_element/pe_sparse.v) implements the MAC and zero gating. |
| [scripts/](scripts/) | Start with the [Python reference model](scripts/matmul_model.py), then see [vector generation](scripts/vectors.py) and the [regression runner](scripts/regression.py). |
| [tb/](tb/) | Use [top_tb.sv](tb/top_tb.sv) for directed integration tests and [uvm_top.sv](tb/uvm/uvm_top.sv) for UVM. |
| [sva/](sva/) | Find assertions for the core, APB4, AXI4-Stream and integrated top. |
| [syn/vivado/](syn/vivado/) | Find clock constraints and scripts for synthesis, implementation and power estimation. |
| [docs/](docs/) | Browse [interface specifications](docs/specification/), [reports](docs/reports/) and the [waveform walkthrough](docs/waveforms/README.md). |

Simulation and implementation commands create local outputs under `build/` and `results/` as needed. Published results live in [docs/reports/](docs/reports/).

## Architecture

```mermaid
flowchart TB
    H["APB4 host"] -->|Configure and start| C["Control registers"]
    C -->|Status and IRQ| H
    W["Weight stream"] -->|N rows| G["Weight-stationary array"]
    A["Activation stream"] -->|M rows| G
    C -->|Start and mode| G
    G -->|Skip count| C
    G -->|INT32 rows| S["Raw or ReLU selection"]
    C -->|ReLU enable| S
    S --> F["Two-entry output FIFO"]
    F -->|M rows| Y["Result stream"]
    F -.->|Full stalls the grid| G
    F -.->|Final transfer signals completion| C
    classDef core fill:#164e63,color:#fff,stroke:#0e7490
    class G,C core
```

The [top module](rtl/top/accelerator_top.v) connects the [APB4 controller](rtl/apb/apb_control.v) and [stream wrapper](rtl/axis/array_axis.v) on one clock. The diagram shows the main data and control paths.

### Run one job

1. While idle, write `0x06` to CONFIG at `0x04` for V2 with ReLU. Write `1` to CTRL at `0x00` to start.
2. Send the N×N weight matrix bottom row first. Each PE retains one weight. Lane 0 occupies the least significant bits.
3. Stream M activation rows of N elements each. Assert TLAST on the last beat of each input packet. Activations move right and partial sums move down.
4. Accept M output rows. Busy remains high until the final result leaves the FIFO. One rising edge later, APB captures the skip count and sets the completion flag.

See the [register map](docs/specification/apb.md), [stream framing rules](docs/specification/axis.md), [interrupt and error handling](docs/specification/top.md) and [core dataflow](docs/architecture/design.md).

### What sparsity changes

| Mode | When a valid MAC is skipped |
|---|---|
| V0 · dense | Never |
| V1 · weight gating | Weight is zero |
| V2 · dual-sided gating | Weight or activation is zero |

APB4 rejects reserved mode `11`. The standalone array maps it to V0. A skipped MAC forwards the incoming partial sum and preserves the pipeline schedule.

**More skips did not always reduce estimated power.** In the 8×8 workload with 50% zeros in each input, V2 skipped 30,770 of 40,960 MACs and matched V0 at 90 mW. V1 skipped 20,480 and had the lowest estimate at 87 mW. The [60 post-route SAIF estimates](docs/reports/power.md) cover dynamic power of the array core only.

## UVM verification

```mermaid
flowchart TB
    T["Directed and seeded sequences"] --> P["APB4 agent"]
    T --> X["Weight and activation sources"]
    T --> Y["Result sink with backpressure"]
    P <-->|Register transfers| D["accelerator_top"]
    X -->|Input packets| D
    D -->|Output packets| Y
    P -.-> M["Transactions observed by the four monitors"]
    X -.-> M
    Y -.-> M
    M --> B["Scoreboard with matrix reference model"]
    M --> V["Job coverage subscriber"]
    P -.->|APB monitor in RAL test| R["Register predictor"]
    R --> L["Register mirror"]
    classDef check fill:#164e63,color:#fff,stroke:#0e7490
    class B,V,L check
```

The [environment](tb/env/accelerator_env.svh) sends observed transfers to the [scoreboard](tb/scoreboard/accelerator_scoreboard.svh) and coverage subscriber. The [reference model](tb/scoreboard/matrix_reference.svh) predicts each output row from accepted inputs. The scoreboard checks row order, data, TLAST and the completed skip count. The [register test](tb/tests/ral_test.svh) uses an APB adapter and explicit predictor to check the register mirror.

The regression passed **16 UVM runs** across both sizes with seeds 42 and 2027. Each size contributed 54 directed and 72 seeded jobs to the [UVM coverage plan](docs/reports/uvm_coverage.md).

| Functional coverage plan | 4×4 | 8×8 |
|---|---:|---:|
| Core | 114/114 | 114/114 |
| APB4 | 64/64 | 64/64 |
| AXI4-Stream | 48/48 | 48/48 |
| Integrated top | 32/32 | 32/32 |
| UVM jobs | 78/78 | 78/78 |

Each plan counts its own defined scenarios. The [verification report](docs/reports/results.md) separately lists line, branch and toggle coverage, including unhit points.

## Reproduce the results

For the full regression, add Icarus Verilog, `vvp` and Vivado XSim with UVM 1.2 to PATH. Run from the repository root.

```bash
make regression
```

The runner builds a fresh copy of the simulation sources and checks all five functional plans for each size. It records the Git revision, working tree status, stage logs, coverage reports and `summary.txt` under `results/regression/`. Code coverage has no percentage threshold.

| Task | Command or guide |
|---|---|
| Exhaustive signed INT8 operand checks | `make pe-exhaustive` |
| UVM suite only | `bash scripts/run_uvm_interfaces.sh` |
| Integrated Vivado implementation | `bash syn/vivado/scripts/run_top_ooc.sh` |
| Standalone core implementation | [Timing study](docs/reports/timing.md) |
| Power sweep with routed core checkpoints | [Power methodology](docs/reports/power.md) · [CSV](docs/reports/power.csv) · [Plot](docs/reports/power.svg) |
| Design discussion | [Interview walkthrough](docs/interview.md) |
