# Verification record

This record covers the standalone PE and the 4×4 and 8×8 arrays through commit `99d179c`. It combines Linux regression logs and coverage reports from Verilator 5.032, Python 3 and the Icarus exhaustive test. The array counts include the directed half-peak ReLU vector.

## Regression results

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

The reports merge array and reset simulations within each size. One hit covers a point. Counts include parameter variants and combine matching module points across instances. They exclude testbench and assertion sources. A line point can represent multiple source lines.

| Array | Line points | Branch points | Toggle points |
|---|---:|---:|---:|
| 4×4 | 31/35 (88.57%) | 37/40 (92.50%) | 1,711/1,821 (93.96%) |
| 8×8 | 47/51 (92.16%) | 53/56 (94.64%) | 2,927/3,085 (94.88%) |

- **Control paths.** The array instantiates runtime PEs. Fixed-mode paths and the direct reserved PE case are outside this configuration. The two-bit state register uses all four binary encodings, leaving no unused binary value to exercise the default case.
- **ReLU.** With a zero initial sum, each output is at most N × 16,384 because (−128) × (−128) = 16,384. The maxima are 65,536 and 131,072. Bits 17–31 in each 4×4 ReLU lane and 18–31 in each 8×8 lane therefore remain zero. The half-peak row exercises bit 15 or 16 respectively.
- **Counters.** At most N² skips can occur per advancing cycle. The current longest tile has 19 rows, limiting its total to 304 or 1,216 skips. Longer packets may exercise higher counter bits. No points were removed to increase the reported percentages.

### Standalone PE coverage

| COMPILE_MODE | Line points | Branch points | Toggle points |
|---|---:|---:|---:|
| 0 — fixed dense | 5/10 | 6/14 | 213/214 |
| 1 — fixed weight gating | 5/10 | 8/14 | 214/214 |
| 2 — runtime | 8/10 | 11/14 | 214/214 |

Each instance retains points for paths disabled by its compile-time parameter. Dense mode also keeps `skip_pulse` low. The 30 zero-hit points across the three instances are consistent with those choices. These raw counts have no waivers. The separate Icarus exhaustive run contributes no counters to this report.

## Reproduce from the repository root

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

## Optimized array follow-up

The coverage tables above describe the pre-optimization baseline. With the lane-0 valid signal and local operand selection enabled, both sizes passed 888 tile runs, all three reset scenarios and 114/114 functional bins in Verilator. Recorded array and reset events matched the previous lane-0 implementation byte for byte. This comparison covers the exercised transactions. The standalone PE defaults to the original operand isolation policy.

See the [post-route timing study](timing.md) for implementation results. Re-run RTL coverage on the optimized sources before quoting code coverage for this revision.
