`timescale 1ns/1ps
//=====================================================================
// Module   : pe_sparse
// File     : rtl/processing_element/pe_sparse.v
// Language : Verilog-2001 (plain Verilog, no SystemVerilog)
//
// WHAT THIS MODULE IS
// -------------------
// One Processing Element (PE) of the systolic array.
// The 4x4 array will be built from 16 copies of this small block.
//
// Each PE does exactly one job :
//
//     acc_out = acc_in + (act_in * stored_weight)
//
// HOW IT FITS IN THE ARRAY
// ------------------------
//   - activation flows  LEFT -> RIGHT   (horizontal)
//   - partial sum flows TOP  -> BOTTOM  (vertical)
//   - the weight stays inside the PE     (weight-stationary)
//
// THE SPARSITY TRICK
// ------------------
//     5 x 0 = 0    0 x 7 = 0    0 x 0 = 0
//
// A multiply with a zero operand adds nothing to the answer,
// so we can SKIP it. Skipping saves switching activity, which
// can reduce dynamic power. The final answer never changes.
//
// MODES
// -----
//   COMPILE_MODE = 0 : V0 - always multiply            (baseline)
//   COMPILE_MODE = 1 : V1 - skip if stored weight is 0
//   COMPILE_MODE = 2 : V0/V1/V2 chosen at runtime by gate_mode
//
//   gate_mode : 00 = V0, 01 = V1, 10 = V2, 11 = reserved (no MAC)
//
// PRIORITIES INSIDE THE PIPELINE (highest first)
// ----------------------------------------------
//   1. reset        (rst_n = 0)
//   2. weight load  (weight_load = 1)
//   3. stall        (en = 0)  -> all registers freeze
//   4. compute      (en = 1)
//=====================================================================

module pe_sparse #(
    // Hardware flavor, fixed at synthesis time
    parameter COMPILE_MODE = 2,
    // Default keeps the standalone PE's idle operand isolation.
    parameter LOCAL_OPERANDS = 1'b0
) (
    //------------- clock and control -------------
    input  wire               clk,         // system clock
    input  wire               rst_n,       // reset, active low
    input  wire               en,          // 0 = stall (freeze)
    input  wire               weight_load, // 1 = store weight_in
    input  wire [1:0]         gate_mode,   // mode select

    //------------- data in -------------
    input  wire               valid_in,    // 1 = act_in is real data
    input  wire               last_in,     // 1 = final activation row of the tile
    input  wire signed [7:0]  act_in,      // activation  (INT8)
    input  wire signed [7:0]  weight_in,   // new weight  (INT8)
    input  wire signed [31:0] acc_in,      // partial sum (INT32)

    //------------- data out -------------
    output reg  signed [7:0]  act_out,     // activation to right PE
    output wire signed [7:0]  weight_out,  // stored weight
    output reg                valid_out,   // 1 = outputs are real
    output reg                last_out,    // last flag, 1 cycle delayed
    output reg  signed [31:0] acc_out,     // updated partial sum
    output reg                skip_pulse   // 1 = skipped a valid MAC
);

    //=================================================================
    // STEP 1 : Weight storage (the "stationary" part)
    //=================================================================

    reg signed [7:0] w_reg;   // the stored weight
    reg              w_nz;    // 1 = stored weight is NOT zero

    // Show the stored weight outside (used for weight loading chain)
    assign weight_out = w_reg;

    //=================================================================
    // STEP 2 : Decide if we want the MAC this cycle (sparsity logic)
    //=================================================================
    // This block is combinational (no clock).
    // "always @(*)" means : recalculate whenever any input changes.
    //
    // COMPILE_MODE is a constant, so the synthesis tool will cut
    // away the branches that can never happen. Each COMPILE_MODE
    // therefore builds different hardware, but this code is easy
    // to read and easy to explain.
    //=================================================================

    reg mac_requested;

    always @(*) begin

        mac_requested = 1'b0;        // default : no MAC

        if (valid_in == 1'b1) begin

            if (COMPILE_MODE == 0) begin
                // ---- V0 : dense, always multiply ----
                mac_requested = 1'b1;

            end else if (COMPILE_MODE == 1) begin
                // ---- V1 : skip zero weights ----
                if (w_nz == 1'b1)
                    mac_requested = 1'b1;

            end else if (COMPILE_MODE == 2) begin
                // ---- runtime mode selection ----
                case (gate_mode)
                    2'b00 : mac_requested = 1'b1;          // V0
                    2'b01 : if (w_nz)                      // V1
                                mac_requested = 1'b1;
                    2'b10 : if (w_nz && (act_in != 8'sd0)) // V2
                                mac_requested = 1'b1;
                    default : mac_requested = 1'b0;        // reserved
                endcase
            end
            // Any other COMPILE_MODE : stays 0 (safe)
        end
    end

    //=================================================================
    // STEP 3 : Final MAC decision
    //=================================================================
    // No MAC while loading a weight, and no MAC while stalled.
    //=================================================================

    wire do_mac;

    assign do_mac = mac_requested && en && !weight_load;

    //=================================================================
    // STEP 4 : Operand isolation (the power-saving trick)
    //=================================================================
    // When a MAC is skipped, force BOTH multiplier inputs to 0.
    // The multiplier then has nothing to switch, so it burns
    // less power if preserved in synthesis. This is the whole point of the
    // project, so we can measure it later with SAIF power flow.
    //=================================================================

    wire signed [7:0] mul_a;   // multiplier input : activation
    wire signed [7:0] mul_b;   // multiplier input : weight

    // Local isolation depends only on valid, mode and operand values.
    // The multiplier may stay active on a stall or load, but register
    // priority still prevents a MAC update or a new skip event then.
    wire use_operands = LOCAL_OPERANDS ? mac_requested : do_mac;
    assign mul_a = use_operands ? act_in : 8'sd0;
    assign mul_b = use_operands ? w_reg  : 8'sd0;

    //=================================================================
    // STEP 5 : Multiply and accumulate arithmetic
    //=================================================================
    // INT8 x INT8   -> result always fits in INT16
    // sign-extend   -> pad the top 16 bits with the sign bit
    // INT32 add     -> wraps naturally like a 32-bit register
    //=================================================================

    wire signed [15:0] product;      // INT8 x INT8 = INT16
    wire signed [31:0] product_ext;  // product, sign-extended to 32
    wire signed [31:0] acc_next;     // next accumulator value

    assign product     = mul_a * mul_b;
    assign product_ext = {{16{product[15]}}, product};
    assign acc_next    = acc_in + product_ext;

    // Note : when use_operands = 0, mul_a and mul_b are both 0,
    // so acc_next = acc_in + 0 = acc_in.
    // A skipped MAC therefore forwards the partial sum unchanged.

    //=================================================================
    // STEP 6 : Registered pipeline behavior
    //=================================================================
    // "<=" is a non-blocking assignment : all registers update
    // together at the clock edge, like real flip-flops.
    //
    // Priority chain (top wins) :
    //   reset  >  weight_load  >  en  >  (hold)
    //=================================================================

    always @(posedge clk or negedge rst_n) begin

        //------------- 1. RESET -------------
        if (rst_n == 1'b0) begin
            w_reg      <= 8'sd0;
            w_nz       <= 1'b0;
            act_out    <= 8'sd0;
            acc_out    <= 32'sd0;
            valid_out  <= 1'b0;
            last_out   <= 1'b0;
            skip_pulse <= 1'b0;

        //------------- 2. WEIGHT LOAD -------------
        end else if (weight_load == 1'b1) begin
            w_reg <= weight_in;
            w_nz  <= (weight_in != 8'sd0);   // 1 if weight not zero

            // No compute outputs during loading
            valid_out  <= 1'b0;
            last_out   <= 1'b0;
            skip_pulse <= 1'b0;

        //------------- 3. COMPUTE -------------
        end else if (en == 1'b1) begin

            // Move the activation to the right neighbor
            act_out <= act_in;

            // Pass the control flags down the pipeline
            valid_out <= valid_in;
            last_out  <= valid_in ? last_in : 1'b0;

            // Update the accumulator only for valid data.
            // (If the MAC was skipped, acc_next == acc_in,
            //  so the partial sum passes through unchanged.)
            if (valid_in == 1'b1)
                acc_out <= acc_next;

            // Tell the outside world we skipped a valid MAC
            skip_pulse <= valid_in && !do_mac;
        end

        //------------- 4. STALL -------------
        // en = 0 and weight_load = 0 :
        // nothing is assigned, so every register keeps its value.
    end

endmodule
