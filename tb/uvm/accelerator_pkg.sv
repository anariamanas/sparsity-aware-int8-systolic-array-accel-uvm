`timescale 1ns/1ps
package accelerator_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    localparam int N = `ACCEL_N;
    typedef virtual apb_if apb_vif_t;
    typedef virtual axis_if #(8*N) input_vif_t;
    typedef virtual axis_if #(32*N) output_vif_t;
    `include "interface_test.svh"
    `include "apb_item.svh"
    `include "apb_driver.svh"
    `include "apb_monitor.svh"
    `include "apb_agent.svh"
    `include "apb_register_seq.svh"
    `include "apb_agent_test.svh"
    `include "axis_item.svh"
    `include "axis_driver.svh"
    `include "axis_monitor.svh"
    `include "axis_agent.svh"
    `include "axis_packet_seq.svh"
    `include "axis_agent_test.svh"
    `include "matrix_reference.svh"
    `include "accelerator_scoreboard.svh"
    `include "uvm_job_coverage.svh"
    `include "accelerator_env.svh"
    `include "scoreboard_test.svh"
    `include "accelerator_regs.svh"
    `include "apb_reg_adapter.svh"
    `include "ral_test.svh"
    `include "random_stimulus.svh"
    `include "random_matrix_test.svh"
    `include "coverage_test.svh"
endpackage
