# Five-minute interview demo

## 1. Show the waveform

Run make demo and open build/array.vcd in GTKWave. Expand array_tb, then dut. Add clk, start, dut.selected, w_valid, w_ready, a_valid, a_ready, a_last, y_valid, y_ready, result, relu, y_last, skip_count and done. Display packed data in hex and skip_count as unsigned decimal. Zoom to the first tile. mode returns to zero after start, so watch selected to see the latched mode.

## 2. Predict the answer before simulating

The first 4×4 test multiplies four copies of [-128, 0, 1, 127] by the identity matrix. Lane zero is on the right of the hex word. Input 7f010080 gives raw output 0000007f_00000001_00000000_ffffff80. ReLU changes only ffffff80 to 00000000.

| Mode | Logical MACs | Skipped | Reason |
|---|---:|---:|---|
| V0 | 64 | 0 | Always compute valid products |
| V1 | 64 | 48 | Twelve zero weights used four times |
| V2 | 64 | 52 | One more zero activation on a diagonal weight in each row |
| Reserved via wrapper | 64 | 0 | Controller selects dense |

Each setting runs twice. On the second run find y_valid high while y_ready is low. The data, last marker and counter must hold. A stalled row transfers only on the edge where both signals are high.

## 3. Explain two bugs

**Real validation defect.** The original Python model accepted matmul([[1]], [[]]) and returned a row with zero columns. The new check rejects it with ValueError. Run make python and find test_empty_weight_row.

**Deliberately injected RTL fault.** In a disposable copy only, change the counter enable from advance to busy. A PE can hold a registered skip high while the output is blocked. Counting each wall-clock cycle counts one event repeatedly. The following exercise leaves your original source untouched. Expect a test failure.

    lab=$(mktemp -d)
    cp -r Makefile rtl tb scripts sva "$lab/"
    (cd "$lab" && sed -i 's/else if(advance) skip_count/else if(busy) skip_count/' rtl/systolic_array/systolic_array.v && make demo)

The unmodified version must pass make demo. Explain why clearing the event without coordinating its consumer could also lose a skip.

## 4. Practice explaining design decisions

- Why stationary weights? Each weight loads once and is reused for M rows. For four rows that is four uses per PE.
- Why skew? Row 2 must wait two cycles for the partial sum to arrive from the two preceding PEs. Without the delay the PE can mix different input rows.
- Why apply ReLU at the end? A partial sum of -5 followed by +8 gives 3. Clamping early produces 8.
- Why test with Python? It computes the dense mathematical answer independently of the RTL schedule. The SV scoreboard checks when the answer appears and counts transfers.
- How would you verify actual power savings? Use identical vectors, device, clock and constraints. Compare switching activity and post-synthesis power for each mode. Account for gating overhead and distinguish one runtime-selectable design from separately synthesized fixed designs.
- What remains unverified? Examples include mid-tile array reset, exhaustive functional coverage, real protocol integration and physical timing.

## Four-week preparation plan

1. Trace one dot product by hand, explain signed extension, then run the PE tests.
2. Draw the grid from memory and demonstrate the identity case and stalls.
3. Reproduce the counter fault. Write one more directed test for reset during DRAIN. Run synthesis if available.
4. Practice a two-minute walkthrough and answer questions from a waveform. Add only measurements you can reproduce to your resume.

After you can demonstrate and explain the implementation, adapt this resume bullet to your own contribution.

> Integrated and verified a parameterized INT8 weight-stationary systolic array with INT32 outputs, operand isolation and skip counting. Checked 4×4 and 8×8 configurations against Python using self-checking SystemVerilog and assertions.
