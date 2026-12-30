# Weight-Stationary Systolic Array Dataflow

## 1. Overview

The accelerator performs matrix multiplication:

\[
Y = A \times W
\]

It uses a parameterized S × S Weight-Stationary systolic array.

- Primary configuration: S = 4 (16 PEs).
- Scalable configuration: S = 8 (64 PEs).
- Activations and weights: signed INT8.
- Partial sums and outputs: signed INT32.

## 2. Weight Preload

Each PE(k,n) stores its stationary weight W[k][n] in `w_reg` and its zero mask in `w_nz`.

- Weights shift vertically from Row 0 to Row S-1.
- Preload occurs on accepted `s_axis_w` handshakes.
- Weights are streamed bottom-row-first: Row S-1 down to Row 0.
- Exactly S preload beats load one complete column.

## 3. Activation Propagation and Input Skew

Each input beat contains one activation row of S signed INT8 values (`S*8` bits).

- Activation lane k receives k cycles of input skew.
- Lane 0 has no initial delay.
- Lane S-1 has S-1 cycles of delay.
- Activations propagate horizontally through each PE with one registered cycle per PE.

## 4. Partial-Sum Propagation

- Top-row PEs receive `acc_in = 32'sd0`.
- Each PE computes its local product and adds it to `acc_in`.
- Partial sums propagate vertically downward.
- Each PE forwards its registered INT32 result to the PE below it.
- No PE accumulates into its own previous `acc_out`.

## 5. Output Collection and Deskew

- Results exit through the bottom row.
- Column n exits at cycle m + S + n, using the defined registered pipeline timing.
- Column n receives S-1-n cycles of output deskew.
- All S output columns are aligned into one S*32-bit output row.
- Results pass through the `m_axis_y` skid buffer.
- ReLU is optional and disabled by default.

The aligned output row corresponds to Y[m][0] through Y[m][S-1].

## 6. Valid and TLAST Propagation

- Valid and last signals receive the same input skew as their corresponding activation lanes.
- They propagate horizontally through the PE rows.
- Invalid input cycles inject bubbles without stopping the pipeline.
- Output valid and TLAST must remain aligned with the deskewed output row.

## 7. Backpressure and Pipeline Stall

When downstream output backpressure occurs:

- Set global pipeline enable `en = 0`.
- Hold input skew, PE pipeline and output deskew registers.
- Prevent new input handshakes.
- Resume all pipeline stages consistently when the output can accept data.

When `s_axis_a_tvalid = 0` and there is no downstream stall:

- Keep `en = 1`.
- Inject `valid_in = 0`.
- Allow existing in-flight transactions to drain.

## 8. Dataflow Summary

| Data | Direction | Behavior |
|---|---|---|
| Weights | Vertical | Stationary storage and preload shifting |
| Activations | Horizontal | Registered forwarding |
| Partial sums | Vertical | INT32 accumulation and forwarding |
| Valid | Horizontal | Pipelined with activations |
| TLAST | Horizontal | Pipelined with valid |
| Results | Bottom row | Output deskew and collection |

## 9. Implementation Status

This document defines the initial architectural contract. Detailed RTL timing, handshakes, buffering and corner cases must be confirmed through simulation and updated when necessary.