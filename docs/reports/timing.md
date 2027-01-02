# Closing the 100 MHz internal timing target

Vivado 2026.2 routed both arrays out of context on `xc7a100tcsg324-1`. The clock constraint was 10 ns, with `BUFGCTRL_X0Y0` modelling an external clock buffer. The final runs used Explore placement and default physical optimization.

## Integrated accelerator

The `accelerator_top` runs include APB4 control, the streaming interfaces, the output FIFO and the array. Both configurations met the 10 ns constraint. The smallest hold margin was 42 ps on the 8×8 top.

| Routed metric | 4×4 | 8×8 |
|---|---:|---:|
| Slice LUTs | 1,803 | 8,252 |
| Slice registers | 1,026 | 3,461 |
| DSPs / block RAM tiles | 0 / 0 | 0 / 0 |
| Worst setup slack | +0.185 ns | +0.271 ns |
| Total negative setup slack | 0 ns | 0 ns |
| Worst hold slack | +0.050 ns | +0.042 ns |
| Worst pulse width slack | +4.500 ns | +4.020 ns |
| Failing setup / hold endpoints | 0 / 0 | 0 / 0 |
| Missing clocks / unconstrained internal endpoints | 0 / 0 | 0 / 0 |
| Missing input / output delays | 85 / 166 | 149 / 294 |

Both worst setup paths start at a mode selection register and end at a PE accumulator. Routing accounts for over half of each data path delay.

| Size | Start and end pins relative to `datapath/core/` | Logic | Routing | Data path |
|---|---|---:|---:|---:|
| 4×4 | `selected_reg[1]/C` → `row[3].col[3].pe/acc_out_reg[17]/D` | 4.143 ns | 5.665 ns | 9.808 ns |
| 8×8 | `selected_reg[0]_rep__3/C` → `row[3].col[6].pe/acc_out_reg[17]/D` | 4.352 ns | 5.469 ns | 9.821 ns |

Run `bash syn/vivado/scripts/run_top_ooc.sh` from the repository root with Vivado configured. The recorded run was `results/vivado/xc7a100tcsg324-1/top-explore-BtiAkv`. Inspect each size's `summary.txt` in the new directory printed by the script.

External input and output delays depend on the surrounding system. These results cover internal paths only. Board timing and maximum frequency remain unverified.

## Standalone array core

| Metric | 4×4 | 8×8 |
|---|---:|---:|
| Processing elements | 16 | 64 |
| Slice LUTs | 1,616 (2.55%) | 8,118 (12.80%) |
| Slice registers | 816 (0.64%) | 3,026 (2.39%) |
| DSPs / block RAM tiles | 0 / 0 | 0 / 0 |
| Worst setup slack | +0.257 ns | +0.182 ns |
| Worst hold slack | +0.056 ns | +0.023 ns |
| Total negative setup / hold slack | 0 / 0 ns | 0 / 0 ns |
| Failing setup / hold endpoints | 0 / 0 | 0 / 0 |
| Unconstrained internal endpoints | 0 | 0 |
| Missing input / output delays | 72 / 242 | 136 / 478 |

The smallest core hold margin was 23 ps. Vivado placed and routed each design independently, so differences between the tables include implementation changes as well as wrapper logic.

## How the 8×8 design changed

| Completed run | Setup slack (ns) | Total negative setup slack (ns) | Failing endpoints | LUTs |
|---|---:|---:|---:|---:|
| Default | −0.682 | −80.767 | 356 | 8,529 |
| Aggressive fanout | −0.682 | −80.767 | 356 | 8,529 |
| Explore | −0.599 | −45.919 | 261 | 8,527 |
| Explore plus routing-only optimization | −0.494 | −44.746 | 263 | 8,527 |
| Lane-0 valid with Explore | −0.632 | −57.265 | 284 | 7,541 |
| Lane-0 valid and local operands with Explore | +0.182 | 0.000 | 0 | 8,118 |

A separate full post-route optimization attempt terminated with signal 11. Its intermediate slack was excluded. The final passing run needed no extra post-route step.

### Why did simplifying valid logic fall short?

After routing-only optimization, 240 of 263 failing endpoints traced back to one deskew valid register. Each output lane has equal pipeline depth after deskew, so the array uses lane 0 for output validity. An assertion checks agreement across lanes. This change saved LUTs but left 284 failing endpoints, all tracing back to state registers.

### What closed timing?

The original PE used the global advance and weight-load controls to select multiplier inputs. That put control logic ahead of multiplication and addition. The array now sets `LOCAL_OPERANDS=1`. Validity, sparsity mode and operand values select the multiplier inputs locally. Register enables and load priority still govern updates, and skipped operations still forward the incoming partial sum.

With the same Explore strategy, setup slack improved by 0.814 ns over the lane-0-only trial at a cost of 577 LUTs. The final design used 411 fewer LUTs than the default baseline. The worst path now starts at a mode register replica. Multiplier inputs may remain active during stalls or loads, so assess switching activity before making power claims.

## Reproduce the standalone core runs

Run from the repository root with Vivado available. The synthesis script refreshes standard synthesis checkpoints. Archive older checkpoints first if needed.

```bash
bash syn/vivado/scripts/run_synth.sh &&
bash syn/vivado/scripts/run_impl.sh --explore 4 8
```

Read each size's `summary.txt` in the printed run directory. Check setup and hold slack, failing endpoints, route status and design-rule reports. For an isolated 8×8 comparison, use `bash syn/vivado/scripts/run_valid_trial.sh`. It takes a source snapshot and runs an extra routing-only pass only if Explore has negative setup slack.
