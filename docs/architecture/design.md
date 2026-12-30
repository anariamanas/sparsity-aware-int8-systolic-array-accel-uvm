# Hardware contract

This edition supersedes the proposed system and PE contracts for this demo only. N is a compile-time constant tested at 4 and 8. A has M rows and N columns. W is N by N. M is determined by the final accepted activation marker. There is no software register map.

## One transaction

1. Assert active-low asynchronous rst_n low, then release it away from the rising edge. Pulse start for one rising edge in IDLE. The controller captures mode. Changes while busy have no effect. A start while busy is ignored.
2. LOAD accepts N weight rows, last matrix row first. For each transfer w_valid and w_ready must both be high at a rising edge. Lane c occupies bits 8c through 8c+7. Each load shifts all old weights one row down. A missing weight beat holds every weight.
3. RUN accepts one activation row when a_valid and a_ready are both high. Lane r is A[m][r] in bits 8r through 8r+7. Hold valid, data and a_last until accepted. Assert a_last only on the final row. Supply at least one row. Missing last prevents completion.
4. Results can appear during RUN. Monitor y_valid from the beginning. On y_valid and y_ready, lane c is signed result[32*c +: 32]. The parallel relu lane is max(0, result). y_last marks the final row. Data outside valid cycles is unspecified.
5. DRAIN advances bubbles after the last accepted input. When the final output transfers, the controller returns to IDLE and pulses done for one cycle. Read skip_count with done. It holds until next start or reset and wraps modulo 2^32. Reset aborts a tile.

Input gaps advance an invalid bubble. A valid output waiting for y_ready freezes the array, both delay chains and the skip counter. Weight, input and output links use independent handshakes. There is a combinational ready path. No bus protocol compliance is implied.

## Arithmetic and timing

PE[r][c] stores W[r][c]. A signed 8 by 8 product fits in 16 bits. Sign extension preserves negative products before the 32-bit wrapping addition. Each PE adds to the partial sum arriving from above. The previous local output belongs to a different activation row.

Number advancing rising edges from zero at the first activation transfer. An input accepted at edge b reaches PE[r][c] at b+r+c. Its partial sum exits the bottom of column c after edge b+N-1+c. With N-1-c deskew delays the row is available after edge b+2N-2 and transfers at edge b+2N-1 if ready. A blocked edge does not advance this index.

For N=4 the first row enters on edge 0. The four raw lanes can transfer at edges 4, 5, 6, 7. Deskew aligns all four for edge 7. For M=4 without gaps or stalls, output transfers occur at 7, 8, 9, 10. That is 11 sampled edges from 0 through 10 inclusive, plus four weight transfers. The start edge is separate. Subsequent rows can transfer every cycle.

## PE decisions

- The PE keeps its fixed INT8 and INT32 widths. COMPILE_MODE 0 fixes dense, 1 fixes weight gating, 2 uses the two-bit gate_mode. The array uses 2.
- 00 computes every valid product. 01 skips zero weights. 10 skips zero weights or zero activations, counting a double zero once. The wrapper maps 11 to 00. Driving 11 directly into the standalone runtime PE still suppresses its MAC.
- Reset outranks weight_load, which outranks en. The wrapper asserts weight_load only on a weight handshake. No overlapping compute and preload.
- A skipped valid product clamps both multiplier inputs and adds zero. There is no explicit adder bypass. An invalid bubble holds acc_out, clears valid and contributes no skip. last travels with valid horizontally, then through deskew.
- skip_pulse is a registered event held during a stall. The counter samples it once on the next advancing edge, including the final transfer. Read the completed count after that edge.
