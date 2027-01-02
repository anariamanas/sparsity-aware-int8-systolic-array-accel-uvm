# APB4 control registers

The peripheral uses a 32-bit data bus and an 8-bit local byte address.
The interconnect selects the peripheral and decodes upper address bits.
Use the same clock and active-low reset as array_axis. Assert reset
asynchronously and release synchronously. PREADY is tied high. Transfers
complete on the rising edge of PCLK with PSEL and PENABLE high.
All PPROT values are accepted. No access permissions are enforced.

| Offset | Register | Access | Reset | Fields |
|---|---|---|---|---|
| 0x00 | CTRL | WO | 0 | Write one to bit 0 to launch |
| 0x04 | CONFIG | RW | 0 | [1:0] mode, [2] enable ReLU |
| 0x08 | STATUS | RO | 0 | [0] busy, [1] done pending, [2] weight error pending |
| 0x0C | SKIP_COUNT | RO | 0 | [31:0] skip count sampled on done |
| 0x10 | IRQ_ENABLE | RW | 0 | [0] done, [1] weight error |
| 0x14 | IRQ_STATUS | RW1C | 0 | [0] done, [1] weight error |
| 0x18 | ARRAY_SIZE | RO | N | [31:0] array dimension, 4 or 8 |
| 0x1C | VERSION | RO | 0x00010000 | [31:16] major, [15:0] minor |

## Access rules

Reserved bits read zero and ignore writes. Only byte zero has writable
fields. A legal write with PSTRB[0] low has no effect. Reads use zero strobes.
CONFIG accepts mode 0 (dense), 1 (weight gating) or 2 (dual gating).
The APB interface rejects reserved mode 3 even though the underlying array
has a dense fallback. A successful CTRL launch drives start during the
access phase so the wrapper samples configuration on the transfer edge.

PSLVERR marks unaligned or undefined addresses, reads of CTRL, writes to
read-only registers, reserved mode writes, low-byte CONFIG writes while busy
and launch requests while busy. Failed accesses have no write side effects.
Read data is zero for undefined addresses and CTRL.

## Firmware sequence

1. Wait for idle. Clear stale events by writing 3 to IRQ_STATUS.
2. Program CONFIG and optionally IRQ_ENABLE. Write 1 to CTRL.
3. Supply the weight and activation packets and accept results as specified
   in [the streaming interface](axis.md).
4. Wait for done pending. Check weight error before using results. Read
   SKIP_COUNT and acknowledge observed IRQ_STATUS bits by writing ones.

Busy is live. Done and the rising edge of weight_error set sticky flags
independent of the enable mask. A new event wins over a simultaneous clear.
The IRQ line is high while any enabled event is pending. Acknowledging an
error while the source remains high does not retrigger it. Starting another
job preserves pending flags and the previous count. The count updates when
the controller samples done, one clock after the final output transfer.
Poll done pending for count validity. A framing error can arrive before done.

## Standalone verification

Run `make -f Makefile.apb apb-test` from the repository root. The testbench
drives the wrapper status inputs directly. Integrated stream testing is a
separate step.

## Standalone functional coverage

Run `make -f Makefile.apb apb-test`. Each configuration requires all 64
bins to be hit. Reports are written to `results/simulation/apb4.csv` and
`results/simulation/apb8.csv`. Each hit represents a sampled transfer
with PSEL, PENABLE and PREADY asserted. One transfer can hit multiple bins.

| Group | Bins | Sampling rule |
|---|---:|---|
| Register offset × direction | 16 | All eight aligned offsets, including prohibited accesses |
| CONFIG byte strobes | 16 | Successful CONFIG writes, including masked writes |
| CONFIG protection values | 8 | Successful CONFIG writes for each PPROT |
| Mode × ReLU | 6 | Accepted CONFIG writes with byte zero enabled |
| Error categories | 6 | Unaligned, unmapped, CTRL read, read-only write, reserved mode, busy |
| IRQ mask | 4 | Accepted IRQ_ENABLE writes with byte zero enabled |
| Control and status events | 8 | Start accepted or masked, busy read, nonzero snapshot read, masked or enabled pending IRQ, both pending, done concurrent with clear |

The coverage monitor observes the peripheral pins. The scoreboard and assertions
check responses and state changes. The mode bins count configuration writes,
so they do not establish that the array executed every configuration.
