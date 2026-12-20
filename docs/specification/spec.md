# Sparsity-Aware INT8 Systolic Array AI Accelerator

**Project:** RTL Design and UVM Verification  
**Status:** Initial Specification — Work in Progress

## 1. Project Overview

This project aims to design and verify a parameterized, sparsity-aware INT8 systolic array accelerator for matrix multiplication.

The accelerator will use a Weight-Stationary dataflow architecture. It will support signed INT8 operands, INT32 accumulation and zero-skipping to reduce unnecessary arithmetic operations.

The design will be implemented using Verilog/SystemVerilog and verified using SystemVerilog Assertions (SVA) and Universal Verification Methodology (UVM).

## 2. Primary Objectives

- Design a parameterized systolic array.
- Implement signed INT8 multiplication and INT32 accumulation.
- Implement weight-stationary dataflow.
- Develop sparsity-aware zero-skipping logic.
- Implement APB4-compatible control and configuration.
- Develop an AXI4-Stream-compatible data interface.
- Build a reusable UVM verification environment.
- Evaluate functional correctness, area, timing and estimated dynamic power.

## 3. Initial Architecture

| Parameter | Initial Target |
|---|---|
| Array dimensions | 4 × 4 |
| Processing elements | 16 |
| Weight precision | Signed INT8 |
| Activation precision | Signed INT8 |
| Accumulator precision | Signed INT32 |
| Dataflow | Weight-Stationary |
| Sparsity support | Exact-zero skipping |
| Control interface | APB4 |
| Data interface | AXI4-Stream |
| RTL language | SystemVerilog |
| Verification | SystemVerilog + UVM |

The 4 × 4 configuration is the initial implementation target. Larger configurations may be evaluated later.

## 4. Functional Blocks

1. APB4 Control and Status Registers
2. AXI4-Stream Input Interface
3. Input Buffering
4. Systolic Array
5. Processing Elements
6. INT8 MAC Units
7. Sparsity Controller
8. Output Buffering
9. Accelerator Top Module

## 5. Sparsity Experiment

The project will investigate multiple zero-skipping implementations.

- V0: Baseline dense MAC architecture.
- V1: Zero detection with multiplication gating.
- V2: Further optimized sparsity-aware architecture, subject to design feasibility.

The implementations will be evaluated under different operand sparsity levels, from 0% to 90%.

Measurements will include:

- Functional correctness
- Resource utilization
- Critical-path timing
- Estimated dynamic power
- Performance overhead

Actual power savings must be established through appropriate synthesis and power analysis; they will not be assumed.

## 6. Verification Plan

The UVM environment will include:

- APB4 agent
- AXI4-Stream agent
- Register model (RAL)
- Driver and monitor components
- Reference/golden model
- Scoreboard
- Functional coverage
- Directed and constrained-random sequences
- Protocol assertions

Planned tests include reset, register access, signed INT8 corner cases, dense matrix multiplication, sparse matrix multiplication and AXI-Stream backpressure.

## 7. Tools

| Purpose | Tool |
|---|---|
| RTL development | VS Code |
| RTL lint and simulation | Verilator |
| UVM simulation | QuestaSim (subject to availability) |
| Waveform analysis | GTKWave |
| Golden model | Python + NumPy |
| FPGA synthesis | Xilinx Vivado |
| Version control | Git and GitHub |

## 8. Project Status

**Current phase:** Repository and documentation setup.

RTL architecture, detailed interface specifications, register addresses, timing requirements and verification implementation are yet to be finalized.

## 9. Future Extensions

- 8 × 8 systolic array configuration
- Additional sparsity optimization
- FPGA implementation and resource analysis
- More advanced performance and power comparisons