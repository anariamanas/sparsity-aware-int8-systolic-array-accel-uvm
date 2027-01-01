# Array streaming interface

One clock domain. Assert rst_n low asynchronously and release synchronously to clk.
Reset aborts the job, discards buffered results and clears status. Restart with fresh weights.

Pulse start for one cycle while busy is low. The wrapper samples mode and relu_en
at that edge and ignores starts while busy. Mode 0 is dense, 1 gates zero weights,
2 gates either zero operand and 3 maps to dense. The future APB block will drive
these controls. Use relu_en=0 for raw results and 1 for final per-lane ReLU.

| Prefix | Direction | TDATA bits for N=4 / N=8 | Packet |
|---|---|---|---|
| s_axis_w | In | 32 / 64 | N weight rows, bottom first |
| s_axis_a | In | 32 / 64 | One or more activation rows in order |
| m_axis_y | Out | 128 / 256 | One result per activation row in order |

All bytes are meaningful. Lane zero occupies the least significant bits.
Weight beat b (zero based) carries W[N-1-b][c] in signed byte c.
Activation beat i carries A[i][k] in signed byte k. Output lane c holds
the signed INT32 dot product for column c, optionally clamped at zero.

Transfer on rising clk with TVALID and TREADY high. Sources assert TVALID
independently of TREADY and keep TVALID, TDATA and TLAST stable until transfer.
Only the final beat has TLAST high. The wrapper counts accepted weights.
An early or missing weight TLAST sets weight_error until reset or the next
accepted start. Framing still uses N beats. Discard results for an errored job.
Reset if the sender cannot finish a packet. Activation TLAST ends input.

A two-entry output FIFO isolates downstream ready from input ready and adds
one cycle of latency without stalls. A full FIFO blocks core output until
space becomes available. busy stays high through the final output transfer.
done pulses for the following cycle, when skip_count is final.

Run `make -f Makefile.axis axis-test` from the repository root.

## Functional coverage

The assertion-enabled regression writes results/simulation/axis4.csv and
results/simulation/axis8.csv. Each size has 48 required bins.

- 32 job bins cross four requested mode encodings, two ReLU settings,
  single versus multiple activation rows and presence of output stalls.
  Mode 3 exercises the dense fallback. A stall requires valid high and ready
  low on a sampled edge. Only completed jobs with correct framing count.
- 16 event bins cover stream waits, gaps, transfers, resumption, weight
  framing errors, reset during a stall and a busy start during a stall.
  Event counts include malformed and aborted traffic. Repeated waits
  contribute one hit per cycle.

Each size runs 111 matrix pairs × 4 modes × 2 output settings × 2 traffic
patterns, plus two completed framing error tests and one reset abort.
The test fails if a bin is empty or the well-framed total differs from 1,776.
These bins cover the project scenarios only.
