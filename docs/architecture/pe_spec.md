# Sparse Processing Element (PE) Specification

**File:** `rtl/pe_sparse.sv`  
**Status:** Architecture finalized — RTL pending

## 1. Overview

The PE performs signed INT8 multiplication and signed INT32 partial-sum accumulation.

The architecture uses Weight-Stationary (WS) dataflow. Each PE stores its weight locally while activations propagate horizontally and partial sums propagate vertically.

## 2. MAC Operation

\[
acc\_out = acc\_in + (act\_in \times w\_reg)
\]

The PE must never accumulate into its own previous `acc_out`.

## 3. Interface

| Signal | Direction | Width | Description |
|---|---|---:|---|
| clk | Input | 1 | Clock |
| rst_n | Input | 1 | Active-low reset |
| en | Input | 1 | Pipeline enable |
| weight_load | Input | 1 | Weight shift enable |
| gate_mode | Input | 2 | Runtime sparsity mode |
| valid_in | Input | 1 | Input valid |
| last_in | Input | 1 | End-of-packet marker |
| act_in | Input | 8 | Signed INT8 activation |
| weight_in | Input | 8 | Signed INT8 preload input |
| acc_in | Input | 32 | Signed INT32 partial sum |
| act_out | Output | 8 | Registered activation forwarding |
| weight_out | Output | 8 | Stationary weight forwarding |
| valid_out | Output | 1 | Registered output valid |
| last_out | Output | 1 | Registered packet marker |
| acc_out | Output | 32 | Registered partial sum |
| skip_pulse | Output | 1 | Registered skipped-operation indicator |

## 4. Weight-Stationary Behavior

- Store the weight in `w_reg`.
- Store its zero-detection result in `w_nz`.
- Update both during `weight_load`.
- Drive `weight_out = w_reg`.
- Forward weights vertically through the PE column.

**Preload order:** Stream weights bottom-row-first, from Row S-1 to Row 0. After S simultaneous shift beats, each PE contains its intended weight.

## 5. Sparsity Modes

| Mode | Behavior |
|---|---|
| V0 (00) | Dense MAC |
| V1 (01) | Skip when stored weight is zero |
| V2 (10) | Skip when weight or activation is zero |
| Reserved (11) | No MAC; treated as invalid configuration |

Compile-time parameter `COMPILE_MODE`:

- 0: Dense-only hardware.
- 1: Weight-gated hardware.
- 2: Runtime selection using `gate_mode`.

## 6. Operand Isolation

When a MAC is skipped, clamp multiplier inputs to zero:

```systemverilog
mul_a = do_mac ? act_in : 8'sd0;
mul_b = do_mac ? w_reg  : 8'sd0;
```

During weight preload, `do_mac` must be zero.

## 7. Sequential Behavior and Priority

Priority:

1. Reset
2. Weight preload
3. Pipeline stall
4. Compute / invalid input

### Reset

Clear all registers, including `w_reg`, `w_nz`, `acc_out`, `act_out`, `valid_out`, `last_out` and `skip_pulse`.

### Weight preload

- Capture `weight_in` into `w_reg`.
- Update `w_nz`.
- Hold `acc_out` and `act_out`.
- Clear `valid_out`, `last_out` and `skip_pulse`.
- Disable multiplier activity.

### Stall (`en == 0`)

When not preloading, hold all registered outputs unchanged.

### Compute (`en == 1`)

- Register activation forwarding.
- If `valid_in`, calculate or bypass the MAC according to the selected mode.
- Register `valid_out`.
- Pipeline `last_in` into `last_out` when valid.
- Register `skip_pulse`.
- If `valid_in == 0`, clear `valid_out`, `last_out` and `skip_pulse`.

## 8. Skip Pulse

`skip_pulse` is registered and aligned with `valid_out`.

It asserts when:

```systemverilog
en && !weight_load && valid_in && !do_mac
```

It holds during a pipeline stall and clears during preload or invalid input.

The top-level accelerator will aggregate PE skip pulses into the APB `SKIP_CNT` register.

## 9. Design Constraints

- Signed INT8 operands.
- Signed INT32 partial sums.
- One-cycle registered compute output.
- Weight preload independent of compute.
- Activation and partial-sum forwarding must preserve systolic timing.
- No self-accumulation into `acc_out`.
- No multiplier input toggling during skipped operations.

## 10. Verification Requirements

Verify:

- Reset behavior.
- Weight preload and shift order.
- V0, V1 and V2 behavior.
- Zero-weight and zero-activation cases.
- Correct partial-sum propagation.
- Activation forwarding.
- Valid and last alignment.
- Stall and resume behavior.
- Operand isolation.
- Skip pulse counting.
- Signed arithmetic corner cases.