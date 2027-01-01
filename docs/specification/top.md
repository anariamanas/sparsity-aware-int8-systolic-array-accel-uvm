# Integrated accelerator

The Verilog-2001 top module `accelerator_top` supports N=4 and N=8.
The [APB4 controller](apb.md) and [stream wrapper](axis.md) share PCLK
and active-low PRESETn. Use synchronous reset release. No clock domain
crossings or external register address decoder are included.

## One transaction

1. While idle, clear pending flags by writing 3 to 0x14. Program IRQ_ENABLE
   at 0x10 and CONFIG at 0x04. For example, 6 selects V2 with ReLU.
2. Write 1 to CTRL at 0x00. The wrapper samples mode and ReLU on this edge.
3. Send N weight rows bottom first and one or more activation rows. Mark
   each packet's last transfer with TLAST. Lane zero occupies the low bits.
4. Accept each result row. Busy stays high until the final output handshake,
   including any time the final result is queued behind backpressure.
5. One rising edge after that transfer, APB captures the final skip count
   and sets done pending. Read STATUS at 0x08 and SKIP_COUNT at 0x0C.
   IRQ reflects enabled pending flags. Write ones to 0x14 to acknowledge.

A weight framing error can raise IRQ before completion. Check IRQ_STATUS
bit 1, discard the job's results and finish draining or reset the design.
Acknowledge only the error bit if still waiting for completion. A reset
also clears configuration, pending flags, masks and the skip snapshot.

## Regression

Run `make -f Makefile.top top-test` from the repository root. Each size runs
111 matrix pairs across three legal modes, raw and ReLU outputs and two
traffic patterns. The 1,332 regular jobs plus two framing fault jobs
complete. A separate job is reset during a blocked output. The testbench
uses Python reference vectors, checks APB readback and IRQ, and instantiates
both interface assertion modules. Internal connections are observed only.

The core's earlier routed timing and power reports cover a smaller design.
The integrated top requires its own timing constraints and implementation.

## Integration assertions and coverage

The top checker observes external pins. It reconstructs the active job from
accepted APB starts and final result transfers, predicts pending flags and
IRQ timing, and checks APB status and skip snapshots. It checks the load
and run handoff and the sign of each output lane when ReLU is selected.

To predict skips, the checker counts zeros in each accepted weight row,
reversing the preload order. Each accepted activation row contributes zero
skips in dense mode. In V1 it contributes the number of zero weights. In
V2 a zero activation contributes N skips for its row, replacing that row's
weight-zero count to avoid counting an operand pair twice.

The same regression writes results/simulation/top4.csv and
results/simulation/top8.csv. Its 32 required bins consist of

- 24 combinations of three APB modes, ReLU off/on, single/multiple rows
  and absence/presence of output stalls. Only well-framed jobs that transfer
  their final result enter these bins.
- Eight events spanning APB and stream behavior, including a status read and
  rejected start during a final stall, rejected configuration during load,
  weight-error and completion interrupt reads, a nonzero skip snapshot,
  error acknowledgment before input and reset during a stall.

The test fails on an empty bin or a total other than 1,332 regular jobs
per size. The bins describe this regression's scenarios only.
