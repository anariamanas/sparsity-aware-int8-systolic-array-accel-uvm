`timescale 1ns/1ps

// Assertion checker for one pe_sparse instance.
//
// This module is verification-only. It does not synthesize into
// the PE hardware.
//
// COMPILE_MODE:
//   0 = dense-only PE
//   1 = weight-zero-gated PE
//   2 = runtime-selectable PE
module pe_sparse_sva #(
    parameter integer COMPILE_MODE = 2
) (
    input logic               clk,
    input logic               rst_n,
    input logic               en,
    input logic               weight_load,
    input logic        [1:0]  gate_mode,

    input logic               valid_in,
    input logic               last_in,
    input logic signed [7:0]  act_in,
    input logic signed [7:0]  weight_in,
    input logic signed [31:0] acc_in,

    input logic signed [7:0]  act_out,
    input logic signed [7:0]  weight_out,
    input logic               valid_out,
    input logic               last_out,
    input logic signed [31:0] acc_out,
    input logic               skip_pulse,

    // Internal PE signals observed by the testbench.
    input logic               do_mac,
    input logic signed [7:0]  mul_a,
    input logic signed [7:0]  mul_b
);

    // --------------------------------------------------------
    // Step 1: Independently calculate when this PE should MAC.
    // --------------------------------------------------------

    logic expected_do_mac;

    always_comb begin
        expected_do_mac = 1'b0;

        // A MAC requires a valid input, enable, and no preload.
        if (valid_in && en && !weight_load) begin

            case (COMPILE_MODE)

                0: begin
                    // V0: always MAC valid input data.
                    expected_do_mac = 1'b1;
                end

                1: begin
                    // V1: MAC only when the stored weight is nonzero.
                    expected_do_mac = (weight_out != 8'sd0);
                end

                2: begin
                    // V2-capable hardware: mode is selected at runtime.
                    case (gate_mode)

                        2'b00: begin
                            // V0: dense operation.
                            expected_do_mac = 1'b1;
                        end

                        2'b01: begin
                            // V1: skip zero weights.
                            expected_do_mac =
                                (weight_out != 8'sd0);
                        end

                        2'b10: begin
                            // V2: skip zero weights or activations.
                            expected_do_mac =
                                (weight_out != 8'sd0) &&
                                (act_in != 8'sd0);
                        end

                        default: begin
                            // Reserved mode: do not MAC.
                            expected_do_mac = 1'b0;
                        end

                    endcase
                end

                default: begin
                    // Unsupported compile-time mode: do not MAC.
                    expected_do_mac = 1'b0;
                end

            endcase
        end
    end


    // --------------------------------------------------------
    // Step 2: Check reset values.
    //
    // This property checks reset values at clock edges.
    // The testbench also checks asynchronous reset between edges.
    // --------------------------------------------------------

    property p_reset_clears_outputs;
        @(posedge clk)
        !rst_n |->
            (act_out    == 8'sd0)  &&
            (weight_out == 8'sd0)  &&
            (acc_out    == 32'sd0) &&
            (valid_out  == 1'b0)   &&
            (last_out   == 1'b0)   &&
            (skip_pulse == 1'b0);
    endproperty

    a_reset_clears_outputs:
        assert property (p_reset_clears_outputs)
        else $error("PE assertion failed: reset did not clear outputs");


    // --------------------------------------------------------
    // Step 3: Check that the mode logic selects the right MAC.
    // --------------------------------------------------------

    property p_mac_decision_matches_mode;
        @(posedge clk) disable iff (!rst_n)
        do_mac == expected_do_mac;
    endproperty

    a_mac_decision_matches_mode:
        assert property (p_mac_decision_matches_mode)
        else $error("PE assertion failed: incorrect do_mac decision");


    // --------------------------------------------------------
    // Step 4: Check operand isolation.
    //
    // If no MAC is performed, both multiplier inputs must be zero.
    // --------------------------------------------------------

    property p_operands_are_isolated;
        @(posedge clk) disable iff (!rst_n)
        !do_mac |->
            (mul_a == 8'sd0) &&
            (mul_b == 8'sd0);
    endproperty

    a_operands_are_isolated:
        assert property (p_operands_are_isolated)
        else $error("PE assertion failed: multiplier operands not isolated");


    // --------------------------------------------------------
    // Step 5: Check that the MAC only runs for legal conditions.
    // --------------------------------------------------------

    property p_mac_requires_valid_enabled_compute;
        @(posedge clk) disable iff (!rst_n)
        do_mac |->
            valid_in &&
            en &&
            !weight_load;
    endproperty

    a_mac_requires_valid_enabled_compute:
        assert property (p_mac_requires_valid_enabled_compute)
        else $error("PE assertion failed: MAC ran outside a compute cycle");


    // --------------------------------------------------------
    // Step 6: Check output flag relationships.
    // --------------------------------------------------------

    property p_last_requires_valid;
        @(posedge clk) disable iff (!rst_n)
        last_out |-> valid_out;
    endproperty

    a_last_requires_valid:
        assert property (p_last_requires_valid)
        else $error("PE assertion failed: last_out asserted without valid_out");


    property p_skip_requires_valid;
        @(posedge clk) disable iff (!rst_n)
        skip_pulse |-> valid_out;
    endproperty

    a_skip_requires_valid:
        assert property (p_skip_requires_valid)
        else $error("PE assertion failed: skip_pulse asserted without valid_out");


    // --------------------------------------------------------
    // Step 7: Check weight loading.
    //
    // A weight loaded on one clock edge must appear at weight_out
    // by the following sampled clock edge.
    // --------------------------------------------------------

    property p_weight_load_updates_weight;
        @(posedge clk) disable iff (!rst_n)
        weight_load |=> (weight_out == $past(weight_in));
    endproperty

    a_weight_load_updates_weight:
        assert property (p_weight_load_updates_weight)
        else $error("PE assertion failed: weight preload did not update weight_out");


    // If weight_load is low, the stored weight must not change.
    property p_weight_holds_without_load;
        @(posedge clk) disable iff (!rst_n)
        !weight_load |=> $stable(weight_out);
    endproperty

    a_weight_holds_without_load:
        assert property (p_weight_holds_without_load)
        else $error("PE assertion failed: stored weight changed without weight_load");


    // --------------------------------------------------------
    // Step 8: Check behavior during a global stall.
    //
    // During a stall, all PE registers must hold their values.
    // weight_load is excluded because it has priority over en.
    // --------------------------------------------------------

    property p_stall_holds_outputs;
        @(posedge clk) disable iff (!rst_n)
        (!en && !weight_load) |=>
            $stable({
                act_out,
                weight_out,
                acc_out,
                valid_out,
                last_out,
                skip_pulse
            });
    endproperty

    a_stall_holds_outputs:
        assert property (p_stall_holds_outputs)
        else $error("PE assertion failed: output changed during a stall");


    // --------------------------------------------------------
    // Step 9: Check weight-preload behavior.
    //
    // Loading a weight must not overwrite the activation or
    // accumulator outputs. It must also clear pipeline flags.
    // --------------------------------------------------------

    property p_preload_holds_data_outputs;
        @(posedge clk) disable iff (!rst_n)
        weight_load |=>
            $stable({act_out, acc_out});
    endproperty

    a_preload_holds_data_outputs:
        assert property (p_preload_holds_data_outputs)
        else $error("PE assertion failed: preload changed data outputs");


    property p_preload_clears_pipeline_flags;
        @(posedge clk) disable iff (!rst_n)
        weight_load |=>
            (!valid_out && !last_out && !skip_pulse);
    endproperty

    a_preload_clears_pipeline_flags:
        assert property (p_preload_clears_pipeline_flags)
        else $error("PE assertion failed: preload did not clear pipeline flags");


    // --------------------------------------------------------
    // Step 10: Check registered activation and control propagation.
    //
    // The PE registers these values on a compute clock edge.
    // The assertions check them at the following sampled edge.
    // --------------------------------------------------------

    property p_activation_is_forwarded;
        @(posedge clk) disable iff (!rst_n)
        (en && !weight_load) |=>
            (act_out == $past(act_in));
    endproperty

    a_activation_is_forwarded:
        assert property (p_activation_is_forwarded)
        else $error("PE assertion failed: activation forwarding is incorrect");


    property p_valid_and_last_are_forwarded;
        @(posedge clk) disable iff (!rst_n)
        (en && !weight_load) |=>
            (valid_out == $past(valid_in)) &&
            (last_out == ($past(valid_in) && $past(last_in)));
    endproperty

    a_valid_and_last_are_forwarded:
        assert property (p_valid_and_last_are_forwarded)
        else $error("PE assertion failed: valid/last propagation is incorrect");


    property p_skip_pulse_is_forwarded;
        @(posedge clk) disable iff (!rst_n)
        (en && !weight_load) |=>
            (skip_pulse == ($past(valid_in) && !$past(do_mac)));
    endproperty

    a_skip_pulse_is_forwarded:
        assert property (p_skip_pulse_is_forwarded)
        else $error("PE assertion failed: skip_pulse is not aligned correctly");


    // --------------------------------------------------------
    // Step 11: Check accumulator behavior for bubbles and skips.
    // --------------------------------------------------------

    // Invalid input data must not change the accumulator.
    property p_bubble_holds_accumulator;
        @(posedge clk) disable iff (!rst_n)
        (en && !weight_load && !valid_in) |=>
            $stable(acc_out);
    endproperty

    a_bubble_holds_accumulator:
        assert property (p_bubble_holds_accumulator)
        else $error("PE assertion failed: invalid cycle changed accumulator");


    // A valid input with a skipped MAC must forward acc_in unchanged.
    property p_skipped_mac_forwards_partial_sum;
        @(posedge clk) disable iff (!rst_n)
        (en && !weight_load && valid_in && !do_mac) |=>
            (acc_out == $past(acc_in));
    endproperty

    a_skipped_mac_forwards_partial_sum:
        assert property (p_skipped_mac_forwards_partial_sum)
        else $error("PE assertion failed: skipped MAC changed partial sum");

    // Step 12: Check the registered result of each expected active MAC.
    // Extend both operands before multiplying. The 32-bit sum wraps
    // exactly as the output register does. Use the stored weight.
    logic signed [31:0] activation_32, weight_32, expected_sum;

    always_comb begin
        activation_32 = {{24{act_in[7]}}, act_in};
        weight_32     = {{24{weight_out[7]}}, weight_out};
        expected_sum  = acc_in + activation_32 * weight_32;
    end

    property p_active_mac_result;
        @(posedge clk) disable iff (!rst_n)
        expected_do_mac |=> (acc_out == $past(expected_sum));
    endproperty

    a_active_mac_result:
        assert property (p_active_mac_result)
        else $error("PE assertion failed: incorrect active MAC result");

endmodule
