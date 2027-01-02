# 4×4 waveform walkthrough

The third job shows why a queued result must keep the accelerator busy. The receiver stalls the last row, software attempts another start, and the controller rejects it. Completion follows the final transfer.

![Five stalled clock edges followed by the final output handshake and completion interrupt](completion.svg)

This excerpt comes from the RTL simulation of `top_tb` with Verilator 5.054. Times refer to the supplied demo stimulus. The clock period is 10 ns. Sample the handshake immediately before each rising edge and inspect the updated registers just after it.

## Generate both traces

Run from the repository root with Verilator, Python 3, GNU Make and a C++ toolchain. The GTKWave layouts use 4×4 bus widths. Regenerate the core trace after running an 8×8 demo.

```bash
make demo N=4
make -f Makefile.top top-demo
```

Open any of these views in GTKWave. Use Zoom Fit to locate the jobs, then zoom in on a time range below.

```bash
gtkwave build/array.vcd docs/waveforms/array4.gtkw
gtkwave build/top4.vcd docs/waveforms/control4.gtkw
gtkwave build/top4.vcd docs/waveforms/stream4.gtkw
gtkwave build/top4.vcd docs/waveforms/mac4.gtkw
```

The short top demo uses the existing APB and stream checks and assertions. It deliberately omits the full coverage check. Run `make -f Makefile.top top-test` for both sizes and all 1,334 completed jobs per size. Keep generated VCD files under `build/`.

## Compare jobs

| Job | Start edge | Final output edge | Mode | ReLU | Skipped MACs |
|---|---:|---:|---|---|---:|
| 1 | 125 ns | 305 ns | V0 | Off | 0 |
| 2 | 455 ns | 635 ns | V1 | Off | 48 |
| 3 | 785 ns | 1,115 ns | V2 | On | 52 |
| 4 | 1,265 ns | 1,425 ns | V2 | Off | 8 |

Jobs 1–3 use the same 4×4 identity weights and four copies of the activation row `[-128, 0, 1, 127]`. The 12 zero weights account for 48 skips across four rows. V2 skips one more operation per row because the activation at lane 1 is zero and its diagonal weight is one. Job 3 adds stalls and attempted writes while busy, so its elapsed time cannot isolate the cost of V2.

### Core and ReLU · array4

The standalone demo runs each mode request twice, first with a ready sink and then with stalls. Read `mode` at `start` because the testbench changes it after launch. The final pair tests the standalone array's reserved-mode fallback to V0. The integrated APB interface rejects that setting.

Lane 0 occupies the low bits. Its raw result is `FFFFFF80` (−128) and its ReLU result is zero. During `y_valid && !y_ready`, inspect the held result, last flag and skip count.

### Streaming and control · stream4 and control4

- At 785 ns the APB START write launches job 3. CONFIG was written with `0x06` for V2 and ReLU. Look for four weight transfers, bottom row first, followed by four activation transfers. Count only edges with VALID and READY both high.
- From 1,065 through 1,105 ns the final result is valid and the sink is unready. Check that TDATA and TLAST remain stable. At 1,095 ns PSLVERR marks the intentional attempt to start while busy.
- At 1,115 ns the sink accepts the last beat. Busy falls and done rises. A high TLAST outside TVALID has no transfer meaning.
- At 1,125 ns the controller captures 52 skips and raises IRQ. Find the subsequent read of address `0x0C` returning `0x34`, followed by a write of one to `0x14` to clear the completion flag.

### Signed multiply-accumulate · mac4

The probes observe row 1, column 0, using zero-based coordinates. At 1,345 ns in job 4, `pe_advance` and `pe_valid` are high. Both operands are −128. The product is 16,384 and the partial sum arriving from row 0 is 16,384. The registered output becomes **32,768** after the edge. The completed first row reaches 65,536 per lane after all four PEs. The second row has two zero activations, yielding 32,768 per lane and eight skips.

If a viewer shows unsigned values, select Signed Decimal for the PE operands, product and sums. The 8-bit pattern `80` represents −128.
