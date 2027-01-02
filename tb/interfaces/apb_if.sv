`timescale 1ns/1ps
interface apb_if(input wire clk, rst_n);
    logic [7:0] addr;
    logic sel, enable, write;
    logic [31:0] wdata;
    logic [3:0] strb;
    logic [2:0] prot;
    wire [31:0] rdata;
    wire ready, slverr, irq;
endinterface
