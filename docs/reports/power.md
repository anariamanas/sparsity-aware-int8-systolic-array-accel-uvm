# Dynamic power across runtime sparsity modes

V1 (zero-weight gating) gave the lowest estimated dynamic power in 15 of 20 size and sparsity combinations and tied for lowest in five. V2 (zero-weight or zero-activation gating) skipped the most MACs at every nonzero sparsity but never used less estimated power than V1 at the reported precision.

![Dynamic power by size and mode, with savings relative to V0](power.svg)

## Mean estimated dynamic power

| Array | V0 dense | V1 | V2 | V1 reduction vs V0 |
|---|---:|---:|---:|---:|
| 4×4 | 30.7 mW | 29.9 mW | 31.0 mW | 2.61% |
| 8×8 | 91.3 mW | 89.4 mW | 90.8 mW | 2.08% |

Each mean weights the ten sparsity levels equally. The reduction is the difference between the V0 and V1 means divided by the V0 mean. The [60 results](power.csv) report individual estimates to 1 mW precision. Treat small differences cautiously.

## What the skip counter shows

At 50% zeros in each 8×8 workload input, V1 skipped 20,480 of 40,960 MACs and reduced estimated dynamic power from 90 to 87 mW. V2 skipped 30,770 MACs (75.12%) and matched V0 at 90 mW. Skips leave the cycle schedule unchanged. The counter alone cannot predict switching activity across the design.

Even V0 fell from 136 to 31 mW as 8×8 input sparsity rose from 0% to 90%. Comparing modes at the same sparsity separates the mode effect from the change in input data. V0 uses the same routed hardware as V1 and V2, including the gating circuitry.

## Method and limits

- Vivado 2026.2, Artix-7 xc7a100tcsg324-1, out-of-context routed arrays at 100 MHz.
- Each mode replayed the same ten tiles of 64 rows per sparsity level. Activation and weight masks used separate seeds (711 and 913), with zero fractions from 0% through 90% in 10-point steps. Each run covered 10,240 logical MACs for 4×4 or 40,960 for 8×8.
- XSim simulated the functional netlist. Vivado used SAIF activity for post-route power estimation. All runs matched every reported design net (4,243 for 4×4 and 17,785 for 8×8).
- Functional simulation omits routed delay effects on glitches. These estimates cover one deterministic workload per point. Board power and variation across seeds remain unmeasured.

## Repeat the sweep

Use the repository root with Vivado and XSim on PATH and the corresponding routed checkpoints available to the sweep script.

```bash
python3 scripts/power_sweep.py --size 4 --sweep
python3 scripts/power_sweep.py --size 8 --sweep
```

Check each run's summary.csv for full SAIF matching before comparing modes.
