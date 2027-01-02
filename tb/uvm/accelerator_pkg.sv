`timescale 1ns/1ps
package accelerator_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    localparam int N = `ACCEL_N;
    typedef virtual apb_if apb_vif_t;
    typedef virtual axis_if #(8*N) input_vif_t;
    typedef virtual axis_if #(32*N) output_vif_t;
    `include "interface_test.svh"
endpackage
