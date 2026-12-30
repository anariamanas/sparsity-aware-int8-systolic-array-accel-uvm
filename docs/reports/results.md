# Verification record

Ran on Linux with Python 3.12.16 and Verilator 5.032 using timing, assertions and tracing. The Python-distributed Verilator build used the verilator-cli launcher and a local C++ precompiled-header flag override. The Makefile defaults to the standard Ubuntu verilator command. Vivado, Icarus, Questa and ModelSim were not run here.

| Test | Observed |
|---|---|
| Python | Six passed, including the added empty-row regression |
| 4×4 Verilog-2001 lint | Passed |
| Original PE testbench and SVA | 35,109 checks, 0 failures |
| 4×4 array | 888 tile runs, 6,960 output rows, 8,384 blocked output cycles |
| 8×8 array | 888 tile runs, 6,992 output rows, 8,572 blocked output cycles |
| 4×4 waveform demo | 8 runs, 32 rows, 32 blocked output cycles |
| Intentional faulty counter in isolated copy | Detected stall instability in the demo |

The 111 matrix pairs per size comprise identity, two signed corner cases and 108 seeded combinations. The latter vary requested activation and weight zero probabilities independently over 0%, 25%, 50%, 75%, 90%, 100% and use M = 1, 4 or 19. Small samples can differ from the requested percentages. Each pair runs across four encodings with and without deterministic stalls. The demo repeats a subset. These counts measure test executions, not functional coverage.

The driver checks accepted rows against dense Python outputs and ReLU, independently computes expected transfer timing, and compares final skip counts against the sparse Python statistics. Assertions check held outputs, last validity and completion. These are simulation results. They do not establish power savings, maximum frequency or full verification closure.
