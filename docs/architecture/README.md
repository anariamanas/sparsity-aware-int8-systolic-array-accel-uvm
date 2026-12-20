# Accelerator Architecture

## 1. Overview

The accelerator consists of a control path, input data path, sparsity controller, systolic processing array and output path.

## 2. Top-Level Block Diagram

```mermaid
flowchart TD
    APB["APB4 Control Interface"] --> CSR["Control and Status Registers"]

    AXI_IN["AXI4-Stream Input"] --> IB["Input Buffers"]
    CSR --> SC["Sparsity Controller"]
    IB --> SC

    SC --> SA["4 x 4 Systolic Array"]
    SA --> OB["Output Buffer"]
    OB --> AXI_OUT["AXI4-Stream Output"]

    SA --> STATUS["Completion and Status"]
    STATUS --> CSR
```

## 3. Block Responsibilities

| Block | Responsibility |
|---|---|
| APB4 | Configuration and control |
| CSR | Stores configuration and status |
| AXI4-Stream Input | Receives input data |
| Input Buffers | Stores activations and weights |
| Sparsity Controller | Detects zero operands and controls skipping |
| Systolic Array | Performs matrix multiplication |
| Output Buffer | Stores computed results |
| AXI4-Stream Output | Transfers results |

## 4. Initial Design Parameters

- Array size: 4 × 4
- Processing elements: 16
- Operand precision: Signed INT8
- Accumulator precision: Signed INT32
- Dataflow: Weight-Stationary
- Sparsity mechanism: Exact-zero skipping

## 5. Design Status

This is the initial logical architecture. Detailed PE interconnections, buffering, data movement, pipeline stages and control timing will be finalized during microarchitecture design.