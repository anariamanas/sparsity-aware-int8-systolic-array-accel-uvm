# Accelerator verification and implementation results

Both configurations passed the full simulation regression. Each hit every bin in all five functional coverage plans. In a separate Vivado run, the integrated accelerator met the 100 MHz internal timing target after routing.

## Simulation regression

Run `make regression` from the repository root. The recorded run was `results/regression/run-v9g01zo6`. The runner prints a new directory for each run. Check its `summary.txt`, stage logs and coverage reports. The regression uses Python 3, Verilator 5.032, Icarus Verilog and XSim 2026.2 with UVM 1.2.

| Functional plan | 4×4 hits | 8×8 hits | Checks exercised |
|---|---:|---:|---|
| Array | 114/114 | 114/114 | Operand classes, mode, control, stalls, reset and ReLU |
| [APB4](../specification/apb.md) | 64/64 | 64/64 | Register access, strobes, interrupts and error responses |
| [AXI4-Stream](../specification/axis.md) | 48/48 | 48/48 | Packet framing, output stalls and recovery |
| [Integrated accelerator](../specification/top.md) | 32/32 | 32/32 | APB configuration through streamed results and completion |
| [UVM jobs](uvm_coverage.md) | 78/78 | 78/78 | Observed transactions across directed and seeded workloads |

These plans overlap. Hitting every defined bin establishes that the monitored scenarios occurred. The scoreboards and assertions check correctness. The separate RTL coverage tables below retain zero-hit points.

### Integrated tests

The top-level testbench completed 1,334 jobs per size, including 1,332 clean jobs and two weight framing error cases. It also exercised reset during a job. Each size saw 13,361 APB transfers. Output stalls lasted 10,779 cycles at 4×4 and 9,931 cycles at 8×8.

The 16 UVM runs passed with zero UVM errors or fatals. Each size ran connectivity, APB agent, AXI4-Stream agent, matrix scoreboard, register model, directed coverage and two seeded matrix tests. The coverage collector combines only the last three runs per size.

| UVM coverage workload | Jobs per size | Output rows per size |
|---|---:|---:|
| Directed | 54 | 378 |
| Seed 42 | 36 | 279 |
| Seed 2027 | 36 | 310 |
| Total | 126 | 967 |

## FPGA results

The [routed timing and utilization report](timing.md) covers the integrated top and the standalone core. The [power study](power.md) covers only the routed array core. Both studies ran separately from the simulation regression.

| Metric | 4×4 | 8×8 |
|---|---:|---:|
| Integrated setup / hold slack at 100 MHz | +0.185 / +0.050 ns | +0.271 / +0.042 ns |
| Integrated slice LUTs / registers | 1,803 / 1,026 | 8,252 / 3,461 |
| Core mean estimated dynamic power, V0 | 30.7 mW | 91.3 mW |
| Core mean estimated dynamic power, V1 | 29.9 mW | 89.4 mW |
| Core mean estimated dynamic power, V2 | 31.0 mW | 90.8 mW |

Each mean weights ten sparsity levels equally, from 0% through 90% in 10 percentage point steps. V1 had the lowest mean estimated dynamic power at both sizes. At 50% zeros in each 8×8 input, V2 skipped 30,770 of 40,960 MACs yet matched V0 at 90 mW. V1 skipped 20,480 and drew an estimated 87 mW. The [60 estimates](power.csv) have 1 mW resolution. Board measurements and integrated power remain open.

## PE and array test details

| Check | Observed result |
|---|---|
| Python reference model | 10 tests passed |
| PE scoreboard with assertions | 35,109 checks passed, zero failures |
| Exhaustive signed INT8 pairs | 65,536 per runtime mode, 196,608 total |
| Skips in exhaustive V0 / V1 / V2 | 0 / 256 / 511 |
| Reset and recovery | LOAD, RUN and blocked DRAIN passed at both sizes |

V1 skips the 256 pairs with a zero weight. V2 also skips the 256 pairs with a zero activation. The pair (0, 0) appears in both sets, giving 256 + 256 − 1 = 511.

| Array | Tile runs | Output rows transferred | Blocked output cycles | Functional bins hit |
|---|---:|---:|---:|---:|
| 4×4 | 888 | 6,968 | 8,396 | 114/114 |
| 8×8 | 888 | 7,000 | 8,584 | 114/114 |

The driver checks signed outputs and ReLU against Python, predicts row timing in advancing cycles and compares the final skip count with the reference model. Assertions also check state transitions, weight loading, mode stability, stalls and completion.

**Why 888 runs?** Each size uses three directed matrix pairs and 108 seeded pairs. The latter cross six requested activation zero probabilities with six weight zero probabilities and three row counts (1, 4 and 19). The probabilities are 0%, 25%, 50%, 75%, 90% and 100%. Actual zero counts vary. Four input encodings and two traffic patterns give 111 × 4 × 2 = 888 runs. The half-peak vector adds one row to an existing tile, giving eight extra output transfers per size.

## What the coverage numbers mean

The 114 functional bins cover 100 combinations of requested mode, activation class and weight class, four FSM transitions, two stall cases, two output transfer cases, three ReLU input signs and three reset phases. The operand classes are −128, other negative, zero, other positive and 127. The monitor reconstructs operand pairs from accepted rows, including operations skipped by the PE. A stalled row counts once when transferred.

The fourth mode request tests the array's fallback from `11` to dense operation. A standalone runtime PE receiving `11` directly suppresses its MAC. The array controller prevents that encoding from reaching the PE.

### Array RTL coverage

The following code coverage tables use the optimized regression reports in `rtl4/`, `rtl8/` and `pe_coverage/` under the run directory. Their scope excludes the APB and streaming wrappers. The reports merge array and reset simulations within each size. One hit covers a point. Counts include parameter variants and combine matching module points across instances. They exclude testbench and assertion sources. A line point can represent multiple source lines.

| Array | Line points | Branch points | Toggle points |
|---|---:|---:|---:|
| 4×4 | 31/35 (88.57%) | 37/40 (92.50%) | 1,712/1,822 (93.96%) |
| 8×8 | 47/51 (92.16%) | 53/56 (94.64%) | 2,928/3,086 (94.88%) |

- **Control paths.** The array instantiates runtime PEs. Fixed-mode paths and the direct reserved PE case are outside this configuration. The two-bit state register uses all four binary encodings, leaving no unused binary value to exercise the default case.
- **ReLU.** With a zero initial sum, each output is at most N × 16,384 because (−128) × (−128) = 16,384. The maxima are 65,536 and 131,072. Bits 17–31 in each 4×4 ReLU lane and 18–31 in each 8×8 lane therefore remain zero. The half-peak row exercises bit 15 or 16 respectively.
- **Counters.** At most N² skips can occur per advancing cycle. The current longest tile has 19 rows, limiting its total to 304 or 1,216 skips. Longer packets may exercise higher counter bits. No points were removed to increase the reported percentages.

### Standalone PE coverage

| COMPILE_MODE | Line points | Branch points | Toggle points |
|---|---:|---:|---:|
| 0 — fixed dense | 5/10 | 6/14 | 214/215 |
| 1 — fixed weight gating | 5/10 | 8/14 | 215/215 |
| 2 — runtime | 8/10 | 11/14 | 215/215 |

Each instance retains points for paths disabled by its compile-time parameter. Dense mode also keeps `skip_pulse` low. The 30 zero-hit points across the three instances are consistent with those choices. These raw counts have no waivers. The separate Icarus exhaustive run contributes no counters to this report.

## Rerun the standalone PE and array tests

```bash
make test N=4
make test N=8
make pe-exhaustive
make pe-coverage
for n in 4 8; do
    make coverage N="$n" || break
    make rtl-coverage N="$n" || break
done
```

Functional reports are in `results/simulation/coverage4.csv` and `coverage8.csv`. Code coverage writes `summary.txt`, `points.csv` and `uncovered.csv` under `results/rtl4/`, `results/rtl8/` and `results/pe_coverage/`. These generated reports are ignored by Git.

An earlier 4×4 waveform demo ran eight tiles, transferred 32 rows and recorded 32 blocked cycles. An isolated counter mutation triggered the stall check. The demo is a subset of the regression.
