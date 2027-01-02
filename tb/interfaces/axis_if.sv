`timescale 1ns/1ps
interface axis_if #(parameter int WIDTH=32)(input wire clk, rst_n);
    logic [WIDTH-1:0] data;
    logic valid, ready, last;
endinterface
