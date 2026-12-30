`timescale 1ns/1ps

// ============================================================
// Project : Sparsity-Aware INT8 Systolic Array AI Accelerator
// File    : pe_sparse_tb.sv
// Purpose : Self-checking functional testbench for pe_sparse
//
// Verification:
//   - Asynchronous reset
//   - Weight preload and retention
//   - Signed INT8 multiplication
//   - Signed INT32 accumulation
//   - INT32 overflow and wraparound
//   - V0, V1 and V2 sparsity modes
//   - Operand isolation
//   - Activation forwarding
//   - Valid and last propagation
//   - Pipeline bubbles
//   - Global stall and resume
//   - Reserved runtime mode
//   - Compile-time mode selection
//   - Randomized functional testing
// ============================================================

module pe_sparse_tb;

    // ========================================================
    // 1. Testbench parameters
    // ========================================================

    localparam integer CLK_PERIOD = 10;
    localparam integer RANDOM_TESTS = 1000;

    localparam logic [1:0] V0       = 2'b00;
    localparam logic [1:0] V1       = 2'b01;
    localparam logic [1:0] V2       = 2'b10;
    localparam logic [1:0] RESERVED = 2'b11;


    // ========================================================
    // 2. Common DUT input signals
    // ========================================================

    logic               clk;
    logic               rst_n;
    logic               en;
    logic               weight_load;

    logic        [1:0]  gate_mode;

    logic               valid_in;
    logic               last_in;

    logic signed [7:0]  act_in;
    logic signed [7:0]  weight_in;
    logic signed [31:0] acc_in;


    // ========================================================
    // 3. DUT output signals
    //
    // Index 0 = COMPILE_MODE 0
    // Index 1 = COMPILE_MODE 1
    // Index 2 = COMPILE_MODE 2
    // ========================================================

    wire signed [7:0]  act_out    [0:2];
    wire signed [7:0]  weight_out [0:2];
    wire signed [31:0] acc_out    [0:2];

    wire valid_out  [0:2];
    wire last_out   [0:2];
    wire skip_pulse [0:2];


    // ========================================================
    // 4. DUT instantiation
    // ========================================================

    // --------------------------------------------------------
    // DUT 0 : Dense-only hardware
    // --------------------------------------------------------

    pe_sparse #(
        .COMPILE_MODE(0)
    ) dut_dense (
        .clk         (clk),
        .rst_n       (rst_n),
        .en          (en),
        .weight_load (weight_load),
        .gate_mode   (gate_mode),

        .valid_in    (valid_in),
        .last_in     (last_in),
        .act_in      (act_in),
        .weight_in   (weight_in),
        .acc_in      (acc_in),

        .act_out     (act_out[0]),
        .weight_out  (weight_out[0]),
        .valid_out   (valid_out[0]),
        .last_out    (last_out[0]),
        .acc_out     (acc_out[0]),
        .skip_pulse  (skip_pulse[0])
    );


    // --------------------------------------------------------
    // DUT 1 : Weight-zero gating hardware
    // --------------------------------------------------------

    pe_sparse #(
        .COMPILE_MODE(1)
    ) dut_weight (
        .clk         (clk),
        .rst_n       (rst_n),
        .en          (en),
        .weight_load (weight_load),
        .gate_mode   (gate_mode),

        .valid_in    (valid_in),
        .last_in     (last_in),
        .act_in      (act_in),
        .weight_in   (weight_in),
        .acc_in      (acc_in),

        .act_out     (act_out[1]),
        .weight_out  (weight_out[1]),
        .valid_out   (valid_out[1]),
        .last_out    (last_out[1]),
        .acc_out     (acc_out[1]),
        .skip_pulse  (skip_pulse[1])
    );


    // --------------------------------------------------------
    // DUT 2 : Runtime-selectable hardware
    // --------------------------------------------------------

    pe_sparse #(
        .COMPILE_MODE(2)
    ) dut_runtime (
        .clk         (clk),
        .rst_n       (rst_n),
        .en          (en),
        .weight_load (weight_load),
        .gate_mode   (gate_mode),

        .valid_in    (valid_in),
        .last_in     (last_in),
        .act_in      (act_in),
        .weight_in   (weight_in),
        .acc_in      (acc_in),

        .act_out     (act_out[2]),
        .weight_out  (weight_out[2]),
        .valid_out   (valid_out[2]),
        .last_out    (last_out[2]),
        .acc_out     (acc_out[2]),
        .skip_pulse  (skip_pulse[2])
    );


    // ========================================================
    // 5. Internal signal observation
    //
    // White-box verification of operand isolation.
    // These connections are for simulation only.
    // ========================================================

    wire signed [7:0] observed_mul_a [0:2];
    wire signed [7:0] observed_mul_b [0:2];

    wire observed_do_mac [0:2];

    assign observed_mul_a[0] = dut_dense.mul_a;
    assign observed_mul_a[1] = dut_weight.mul_a;
    assign observed_mul_a[2] = dut_runtime.mul_a;

    assign observed_mul_b[0] = dut_dense.mul_b;
    assign observed_mul_b[1] = dut_weight.mul_b;
    assign observed_mul_b[2] = dut_runtime.mul_b;

    assign observed_do_mac[0] = dut_dense.do_mac;
    assign observed_do_mac[1] = dut_weight.do_mac;
    assign observed_do_mac[2] = dut_runtime.do_mac;

    // SVA checkers are enabled only for Verilator.
    // Icarus can still run the original testbench without the SVA module.
    `ifdef USE_SVA

        genvar g_sva;

        generate
            for (g_sva = 0; g_sva < 3; g_sva = g_sva + 1) begin : g_pe_sva

                // Checker index 0, 1, and 2 matches each PE's COMPILE_MODE.
                pe_sparse_sva #(
                    .COMPILE_MODE(g_sva)
                ) u_pe_sparse_sva (
                    .clk         (clk),
                    .rst_n       (rst_n),
                    .en          (en),
                    .weight_load (weight_load),
                    .gate_mode   (gate_mode),

                    .valid_in    (valid_in),
                    .last_in     (last_in),
                    .act_in      (act_in),
                    .weight_in   (weight_in),
                    .acc_in      (acc_in),

                    .act_out     (act_out[g_sva]),
                    .weight_out  (weight_out[g_sva]),
                    .valid_out   (valid_out[g_sva]),
                    .last_out    (last_out[g_sva]),
                    .acc_out     (acc_out[g_sva]),
                    .skip_pulse  (skip_pulse[g_sva]),

                    .do_mac      (observed_do_mac[g_sva]),
                    .mul_a       (observed_mul_a[g_sva]),
                    .mul_b       (observed_mul_b[g_sva])
                );
            end
        endgenerate
    `endif

    // ========================================================
    // 6. Clock generation
    //
    // Clock period = 10 ns
    // Simulation frequency = 100 MHz
    // ========================================================

    initial begin
        clk = 1'b0;

        forever #(CLK_PERIOD / 2)
            clk = ~clk;
    end


    // ========================================================
    // 7. Waveform generation
    // ========================================================

    initial begin
        $dumpfile("results/simulation/pe_sparse_tb.vcd");
        $dumpvars(0, pe_sparse_tb);
    end


    // ========================================================
    // 8. Reference model and scoreboard storage
    // ========================================================

    logic signed [7:0]  expected_weight;
    logic signed [7:0]  expected_act;

    logic signed [31:0] expected_acc [0:2];

    logic expected_valid;
    logic expected_last;

    logic expected_skip [0:2];
    logic expected_mac  [0:2];

    integer test_count;
    integer check_count;
    integer error_count;

    integer i;

    logic signed [7:0]  random_act;
    logic signed [7:0]  random_weight;
    logic signed [31:0] random_acc;
    logic [31:0] random_bits;

    logic [1:0] random_mode;

    logic random_valid;
    logic random_last;
    logic random_en;
    logic random_load;


    // ========================================================
    // 9. Reference MAC function
    //
    // Uses a signed 64-bit intermediate calculation.
    // The lower 32 bits implement INT32 wraparound.
    //
    // This calculation does not use DUT internal arithmetic.
    // ========================================================

    function automatic signed [31:0] reference_mac(
        input logic signed [7:0]  activation,
        input logic signed [7:0]  weight,
        input logic signed [31:0] partial_sum
    );

        logic signed [63:0] a_ext;
        logic signed [63:0] w_ext;
        logic signed [63:0] acc_ext;
        logic signed [63:0] result;

        begin

            a_ext   = {{56{activation[7]}}, activation};
            w_ext   = {{56{weight[7]}}, weight};

            acc_ext = {{32{partial_sum[31]}}, partial_sum};

            result = acc_ext + (a_ext * w_ext);

            reference_mac = result[31:0];

        end

    endfunction


    // ========================================================
    // 10. Reference sparsity decision
    // ========================================================

    function automatic logic reference_do_mac(
        input integer compile_mode,
        input logic [1:0] mode,
        input logic valid,
        input logic signed [7:0] activation,
        input logic signed [7:0] weight
    );

        begin

            reference_do_mac = 1'b0;

            if (valid) begin

                case (compile_mode)

                    0: begin
                        reference_do_mac = 1'b1;
                    end

                    1: begin
                        reference_do_mac = (weight != 0);
                    end

                    2: begin

                        case (mode)

                            V0: begin
                                reference_do_mac = 1'b1;
                            end

                            V1: begin
                                reference_do_mac =
                                    (weight != 0);
                            end

                            V2: begin
                                reference_do_mac =
                                    (weight != 0) &&
                                    (activation != 0);
                            end

                            default: begin
                                reference_do_mac = 1'b0;
                            end

                        endcase

                    end

                    default: begin
                        reference_do_mac = 1'b0;
                    end

                endcase

            end

        end

    endfunction


    // ========================================================
    // 11. Reset reference model
    // ========================================================

    task automatic reset_reference;

        integer d;

        begin

            expected_weight = 8'sd0;
            expected_act    = 8'sd0;

            expected_valid  = 1'b0;
            expected_last   = 1'b0;

            for (d = 0; d < 3; d = d + 1) begin

                expected_acc[d]  = 32'sd0;
                expected_skip[d] = 1'b0;
                expected_mac[d]  = 1'b0;

            end

        end

    endtask


    // ========================================================
    // 12. Output scoreboard
    //
    // Case inequality (!==) also detects X and Z mismatches.
    // ========================================================

    task automatic check_outputs;

        integer d;

        begin

            for (d = 0; d < 3; d = d + 1) begin

                // Check stored weight
                check_count = check_count + 1;

                if (weight_out[d] !== expected_weight) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d weight_out expected=%0d actual=%0d",
                        $time, d, expected_weight, weight_out[d]
                    );

                end


                // Check activation forwarding
                check_count = check_count + 1;

                if (act_out[d] !== expected_act) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d act_out expected=%0d actual=%0d",
                        $time, d, expected_act, act_out[d]
                    );

                end


                // Check accumulator
                check_count = check_count + 1;

                if (acc_out[d] !== expected_acc[d]) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d acc_out expected=%0d actual=%0d",
                        $time, d, expected_acc[d], acc_out[d]
                    );

                    $display(
                        "       act=%0d weight=%0d acc_in=%0d mode=%b",
                        act_in, expected_weight, acc_in, gate_mode
                    );

                end


                // Check valid propagation
                check_count = check_count + 1;

                if (valid_out[d] !== expected_valid) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d valid_out expected=%b actual=%b",
                        $time, d, expected_valid, valid_out[d]
                    );

                end


                // Check last propagation
                check_count = check_count + 1;

                if (last_out[d] !== expected_last) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d last_out expected=%b actual=%b",
                        $time, d, expected_last, last_out[d]
                    );

                end


                // Check skipped MAC indication
                check_count = check_count + 1;

                if (skip_pulse[d] !== expected_skip[d]) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d skip_pulse expected=%b actual=%b",
                        $time, d, expected_skip[d], skip_pulse[d]
                    );

                end


                // Check last_out cannot be asserted without valid_out
                check_count = check_count + 1;

                if ((last_out[d] === 1'b1) &&
                    (valid_out[d] !== 1'b1)) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d last_out without valid_out",
                        $time, d
                    );

                end


                // Check skip_pulse is aligned with valid_out
                check_count = check_count + 1;

                if ((skip_pulse[d] === 1'b1) &&
                    (valid_out[d] !== 1'b1)) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d skip_pulse without valid_out",
                        $time, d
                    );

                end

            end

        end

    endtask


    // ========================================================
    // 13. Operand isolation checker
    //
    // Checks combinational multiplier inputs before the
    // active clock edge.
    // ========================================================

    task automatic check_operand_isolation;

        integer d;

        logic signed [7:0] expected_mul_a;
        logic signed [7:0] expected_mul_b;

        begin

            for (d = 0; d < 3; d = d + 1) begin

                expected_mac[d] = reference_do_mac(
                    d,
                    gate_mode,
                    valid_in,
                    act_in,
                    expected_weight
                ) && en && !weight_load;

                expected_mul_a =
                    expected_mac[d] ? act_in : 8'sd0;

                expected_mul_b =
                    expected_mac[d] ? expected_weight : 8'sd0;


                // Check MAC enable
                check_count = check_count + 1;

                if (observed_do_mac[d] !== expected_mac[d]) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d do_mac expected=%b actual=%b",
                        $time, d, expected_mac[d],
                        observed_do_mac[d]
                    );

                end


                // Check activation multiplier input
                check_count = check_count + 1;

                if (observed_mul_a[d] !== expected_mul_a) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d mul_a expected=%0d actual=%0d",
                        $time, d, expected_mul_a,
                        observed_mul_a[d]
                    );

                end


                // Check weight multiplier input
                check_count = check_count + 1;

                if (observed_mul_b[d] !== expected_mul_b) begin

                    error_count = error_count + 1;

                    $display(
                        "[FAIL] Time=%0t DUT=%0d mul_b expected=%0d actual=%0d",
                        $time, d, expected_mul_b,
                        observed_mul_b[d]
                    );

                end

            end

        end

    endtask


    // ========================================================
    // 14. Reset task
    //
    // Asserts reset between active clock edges to verify
    // asynchronous reset behavior.
    // ========================================================

    task automatic apply_reset;

        begin

            @(negedge clk);

            rst_n       = 1'b0;
            en          = 1'b0;
            weight_load = 1'b0;

            gate_mode   = V0;

            valid_in    = 1'b0;
            last_in     = 1'b0;

            act_in      = 8'sd0;
            weight_in   = 8'sd0;
            acc_in      = 32'sd0;

            reset_reference();

            // Check reset before the next rising edge.
            #1;

            check_outputs();

            // Keep reset asserted for two rising edges.
            repeat (2)
                @(posedge clk);

            #1;

            check_outputs();

            // Release reset away from the active clock edge.
            rst_n = 1'b1;

            test_count = test_count + 1;

        end

    endtask


    // ========================================================
    // 15. Main transaction task
    //
    // Inputs are driven on the falling edge.
    // DUT registers update on the rising edge.
    // Outputs are checked after NBA updates settle.
    // ========================================================

    task automatic drive_and_check(

        input logic               t_en,
        input logic               t_weight_load,
        input logic        [1:0]  t_mode,

        input logic               t_valid,
        input logic               t_last,

        input logic signed [7:0]  t_act,
        input logic signed [7:0]  t_weight,
        input logic signed [31:0] t_acc

    );

        integer d;

        begin

            @(negedge clk);

            en          = t_en;
            weight_load = t_weight_load;
            gate_mode   = t_mode;

            valid_in    = t_valid;
            last_in     = t_last;

            act_in      = t_act;
            weight_in   = t_weight;
            acc_in      = t_acc;

            // Allow combinational logic to settle.
            #1;

            check_operand_isolation();


            // ------------------------------------------------
            // Update expected reference state
            // ------------------------------------------------

            if (t_weight_load) begin

                // Weight preload has priority over stall.
                expected_weight = t_weight;

                expected_valid = 1'b0;
                expected_last  = 1'b0;

                for (d = 0; d < 3; d = d + 1)
                    expected_skip[d] = 1'b0;

                // Activation and accumulator hold.

            end else if (t_en) begin

                expected_act   = t_act;
                expected_valid = t_valid;
                expected_last  = t_valid && t_last;

                for (d = 0; d < 3; d = d + 1) begin

                    if (t_valid) begin

                        if (expected_mac[d]) begin

                            expected_acc[d] = reference_mac(
                                t_act,
                                expected_weight,
                                t_acc
                            );

                        end else begin

                            // Valid skipped MAC:
                            // forward partial sum unchanged.
                            expected_acc[d] = t_acc;

                        end

                    end

                    // Invalid cycles hold the accumulator.
                    expected_skip[d] =
                        t_valid && !expected_mac[d];

                end

            end

            // During a stall all expected registers hold.

            @(posedge clk);

            // Wait for nonblocking assignments to complete.
            #1;

            check_outputs();

            test_count = test_count + 1;

        end

    endtask


    // ========================================================
    // 16. Weight preload helper task
    // ========================================================

    task automatic load_weight(
        input logic signed [7:0] new_weight
    );

        begin

            drive_and_check(
                1'b1,          // en
                1'b1,          // weight_load
                V0,            // gate_mode
                1'b0,          // valid_in
                1'b0,          // last_in
                8'sd0,         // act_in
                new_weight,    // weight_in
                32'sd0         // acc_in
            );

        end

    endtask


    // ========================================================
    // 17. Main test sequence
    // ========================================================

    initial begin

        // Initialize inputs
        rst_n       = 1'b0;
        en          = 1'b0;
        weight_load = 1'b0;

        gate_mode   = V0;

        valid_in    = 1'b0;
        last_in     = 1'b0;

        act_in      = 8'sd0;
        weight_in   = 8'sd0;
        acc_in      = 32'sd0;

        // Initialize counters
        test_count  = 0;
        check_count = 0;
        error_count = 0;

        reset_reference();

        $display("");
        $display("================================================");
        $display("       PE_SPARSE FUNCTIONAL VERIFICATION");
        $display("================================================");
        $display("COMPILE_MODE 0 : Dense");
        $display("COMPILE_MODE 1 : Weight-zero gating");
        $display("COMPILE_MODE 2 : Runtime selectable");
        $display("================================================");


        // ====================================================
        // TEST 01 : Reset behavior
        // ====================================================

        $display("\n[TEST 01] Asynchronous reset");

        apply_reset();


        // ====================================================
        // TEST 02 : Weight preload
        // ====================================================

        $display("[TEST 02] Weight preload");

        load_weight(8'sd5);

        load_weight(-8'sd7);

        load_weight(8'sd10);


        // ====================================================
        // TEST 03 : Positive signed multiplication
        //
        // Expected = 100 + (5 x 10) = 150
        // ====================================================

        $display("[TEST 03] Positive signed multiplication");

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 04 : Negative activation
        //
        // Expected = 100 + (-5 x 10) = 50
        // ====================================================

        $display("[TEST 04] Negative activation");

        drive_and_check(
            1, 0, V0,
            1, 0,
            -8'sd5, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 05 : Negative weight
        //
        // Expected = 100 + (5 x -10) = 50
        // ====================================================

        $display("[TEST 05] Negative weight");

        load_weight(-8'sd10);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 06 : Both operands negative
        //
        // Expected = 100 + (-5 x -10) = 150
        // ====================================================

        $display("[TEST 06] Both operands negative");

        drive_and_check(
            1, 0, V0,
            1, 0,
            -8'sd5, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 07 : INT8 boundary values
        // ====================================================

        $display("[TEST 07] INT8 boundary values");

        // -128 x -128 = 16384
        load_weight(8'sh80);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sh80, 8'sd0, 32'sd0
        );

        // 127 x -128 = -16256
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd127, 8'sd0, 32'sd0
        );

        // 127 x 127 = 16129
        load_weight(8'sd127);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd127, 8'sd0, 32'sd0
        );

        // -128 x 127 = -16256
        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sh80, 8'sd0, 32'sd0
        );


        // ====================================================
        // TEST 08 : INT32 positive overflow
        //
        // 2147483647 + 1 = -2147483648
        // ====================================================

        $display("[TEST 08] INT32 positive overflow");

        load_weight(8'sd1);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd1, 8'sd0, 32'sh7FFFFFFF
        );


        // ====================================================
        // TEST 09 : INT32 negative overflow
        //
        // -2147483648 - 1 = 2147483647
        // ====================================================

        $display("[TEST 09] INT32 negative overflow");

        drive_and_check(
            1, 0, V0,
            1, 0,
            -8'sd1, 8'sd0, 32'sh80000000
        );


        // ====================================================
        // TEST 10 : V0 dense mode with zero weight
        // ====================================================

        $display("[TEST 10] V0 dense mode with zero weight");

        load_weight(8'sd0);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd12, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 11 : V1 weight-zero skipping
        // ====================================================

        $display("[TEST 11] V1 weight-zero skipping");

        drive_and_check(
            1, 0, V1,
            1, 0,
            8'sd25, 8'sd0, 32'sd200
        );


        // ====================================================
        // TEST 12 : V1 zero activation, nonzero weight
        //
        // V1 must not skip solely because activation is zero.
        // ====================================================

        $display("[TEST 12] V1 zero activation");

        load_weight(8'sd8);

        drive_and_check(
            1, 0, V1,
            1, 0,
            8'sd0, 8'sd0, 32'sd300
        );


        // ====================================================
        // TEST 13 : V2 activation-zero skipping
        // ====================================================

        $display("[TEST 13] V2 activation-zero skipping");

        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sd0, 8'sd0, 32'sd400
        );


        // ====================================================
        // TEST 14 : V2 weight-zero skipping
        // ====================================================

        $display("[TEST 14] V2 weight-zero skipping");

        load_weight(8'sd0);

        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sd12, 8'sd0, 32'sd500
        );


        // ====================================================
        // TEST 15 : Both operands zero
        // ====================================================

        $display("[TEST 15] Both operands zero");

        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sd0, 8'sd0, -32'sd500
        );


        // ====================================================
        // TEST 16 : Incoming partial-sum forwarding
        //
        // The PE must not accumulate into its previous output.
        // ====================================================

        $display("[TEST 16] Incoming partial-sum forwarding");

        load_weight(8'sd4);

        // Expected = 100 + 5 x 4 = 120
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd0, 32'sd100
        );

        // Expected = 10 + 5 x 4 = 30
        // Not 120 + 20 = 140
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd0, 32'sd10
        );

        // Skipped MAC must forward -75 unchanged.
        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sd0, 8'sd0, -32'sd75
        );


        // ====================================================
        // TEST 17 : Valid and last propagation
        // ====================================================

        $display("[TEST 17] Valid and last propagation");

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd6, 8'sd0, 32'sd10
        );

        drive_and_check(
            1, 0, V0,
            1, 1,
            8'sd7, 8'sd0, 32'sd20
        );

        // Invalid input with last asserted.
        // last_out must be cleared.
        drive_and_check(
            1, 0, V0,
            0, 1,
            8'sd8, 8'sd0, 32'sd30
        );


        // ====================================================
        // TEST 18 : Pipeline bubbles
        //
        // Invalid cycles must hold acc_out.
        // Activation forwarding remains enabled.
        // ====================================================

        $display("[TEST 18] Pipeline bubbles");

        drive_and_check(
            1, 0, V2,
            1, 0,
            8'sd10, 8'sd0, 32'sd100
        );

        drive_and_check(
            1, 0, V2,
            0, 0,
            8'sd50, 8'sd0, 32'sd999
        );

        drive_and_check(
            1, 0, V2,
            0, 1,
            -8'sd30, 8'sd0, -32'sd999
        );

        drive_and_check(
            1, 0, V2,
            1, 1,
            8'sd3, 8'sd0, 32'sd25
        );


        // ====================================================
        // TEST 19 : Stall and resume
        // ====================================================

        $display("[TEST 19] Global stall and resume");

        drive_and_check(
            1, 0, V0,
            1, 1,
            8'sd4, 8'sd0, 32'sd100
        );

        // Stall while all incoming data changes.
        drive_and_check(
            0, 0, V2,
            0, 0,
            8'sd60, 8'sd50, 32'sd500
        );

        drive_and_check(
            0, 0, V1,
            1, 0,
            -8'sd20, -8'sd10, -32'sd800
        );

        // Resume operation.
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd2, 8'sd0, 32'sd50
        );


        // ====================================================
        // TEST 20 : Stall during skipped MAC
        // ====================================================

        $display("[TEST 20] Stall during skipped MAC");

        load_weight(8'sd0);

        drive_and_check(
            1, 0, V2,
            1, 1,
            8'sd15, 8'sd0, 32'sd77
        );

        // skip_pulse must hold during stall.
        drive_and_check(
            0, 0, V0,
            0, 0,
            8'sd22, 8'sd4, 32'sd100
        );

        drive_and_check(
            0, 0, V0,
            1, 0,
            8'sd44, 8'sd8, 32'sd200
        );

        // Resume.
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd4, 8'sd0, 32'sd10
        );


        // ====================================================
        // TEST 21 : Weight preload priority over stall
        // ====================================================

        $display("[TEST 21] Weight preload priority over stall");

        drive_and_check(
            0, 1, V2,
            1, 1,
            8'sd20, -8'sd9, 32'sd999
        );

        // Verify that the newly loaded weight is used.
        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd3, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 22 : Weight retention
        //
        // Changing weight_in without weight_load must not
        // modify the stored weight.
        // ====================================================

        $display("[TEST 22] Weight retention");

        load_weight(8'sd6);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd100, 32'sd0
        );

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, -8'sd100, 32'sd0
        );


        // ====================================================
        // TEST 23 : Reserved runtime mode
        //
        // COMPILE_MODE 2 must suppress the MAC.
        // COMPILE_MODE 0 and 1 must ignore gate_mode.
        // ====================================================

        $display("[TEST 23] Reserved runtime mode");

        load_weight(8'sd7);

        drive_and_check(
            1, 0, RESERVED,
            1, 1,
            8'sd6, 8'sd0, 32'sd100
        );


        // ====================================================
        // TEST 24 : Back-to-back runtime mode changes
        // ====================================================

        $display("[TEST 24] Back-to-back runtime mode changes");

        load_weight(8'sd10);

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd0, 8'sd0, 32'sd10
        );

        drive_and_check(
            1, 0, V1,
            1, 0,
            8'sd0, 8'sd0, 32'sd20
        );

        drive_and_check(
            1, 0, V2,
            1, 1,
            8'sd0, 8'sd0, 32'sd30
        );

        drive_and_check(
            1, 0, V0,
            1, 0,
            8'sd5, 8'sd0, 32'sd40
        );


        // ====================================================
        // TEST 25 : Mid-operation asynchronous reset
        // ====================================================

        $display("[TEST 25] Mid-operation asynchronous reset");

        load_weight(8'sd25);

        drive_and_check(
            1, 0, V0,
            1, 1,
            8'sd12, 8'sd0, 32'sd1234
        );

        apply_reset();

        // Stored weight must now be zero.
        drive_and_check(
            1, 0, V1,
            1, 0,
            8'sd10, 8'sd0, 32'sd50
        );


        // ====================================================
        // TEST 26 : Randomized functional verification
        // ====================================================

        $display(
            "[TEST 26] Randomized verification - %0d cycles",
            RANDOM_TESTS
        );

        for (i = 0; i < RANDOM_TESTS; i = i + 1) begin

            // Generate random bits, then explicitly select the required width.
            random_bits = $urandom;
            random_act  = random_bits[7:0];

            random_bits = $urandom;
            random_weight = random_bits[7:0];

            random_bits = $urandom;
            random_acc = random_bits[31:0];

            random_bits = $urandom_range(3, 0);
            random_mode = random_bits[1:0];

            // Approximately 80% enabled cycles.
            random_en = ($urandom_range(99, 0) < 80);

            // Approximately 80% valid inputs.
            random_valid = ($urandom_range(99, 0) < 80);

            // Approximately 15% weight preload cycles.
            random_load = ($urandom_range(99, 0) < 15);

            // Random last indicator, including invalid cycles.
            random_last = ($urandom_range(99, 0) < 20);

            // Introduce additional activation sparsity.
            if ($urandom_range(99, 0) < 30)
                random_act = 8'sd0;

            // Introduce additional weight sparsity.
            if ($urandom_range(99, 0) < 30)
                random_weight = 8'sd0;

            drive_and_check(
                random_en,
                random_load,
                random_mode,
                random_valid,
                random_last,
                random_act,
                random_weight,
                random_acc
            );

        end


        // ====================================================
        // 18. Final verification summary
        // ====================================================

        $display("");
        $display("================================================");
        $display("            VERIFICATION SUMMARY");
        $display("================================================");

        $display("Test groups       : 26");
        $display("DUT configurations: 3");
        $display("Transactions      : %0d", test_count);
        $display("Random cycles     : %0d", RANDOM_TESTS);
        $display("Total checks      : %0d", check_count);
        $display("Failed checks     : %0d", error_count);
        $display("Passed checks     : %0d",
                 check_count - error_count);

        $display("================================================");

        if (error_count == 0) begin

            $display("RESULT : PASS");
            $display("All PE functional checks passed.");
            $display("================================================");

            $finish;

        end else begin

            $display("RESULT : FAIL");
            $display("One or more functional checks failed.");
            $display("================================================");

            $fatal(1, "PE verification failed.");

        end

    end


    // ========================================================
    // 19. Simulation watchdog
    //
    // Prevents an infinite simulation if a task hangs.
    // ========================================================

    initial begin

        #50000;

        $fatal(1, "Simulation timeout: watchdog triggered.");

    end

endmodule