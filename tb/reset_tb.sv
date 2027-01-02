`timescale 1ns/1ps
// Abort a transaction at three different points. After every abort,
// run a fresh tile to check for stale weights, flags or counter events.
module reset_tb #(parameter N=4);
    bit clk, rst_n, start, w_valid, a_valid, a_last, y_ready;
    bit [1:0] mode;
    bit [8*N-1:0] weights, activations;
    wire w_ready, a_ready, y_valid, y_last, busy, done;
    wire [32*N-1:0] result, relu;
    wire [31:0] skip_count;
    systolic_array #(.N(N)) dut(.*);
    always #5 clk = ~clk;
    initial #20000 $fatal(1,"Reset test timeout");

    // All tasks enter and return at a falling edge.
    task automatic reset_now;
        begin
            #1 rst_n=0;
            #1; // Still before the next rising edge. Check asynchronous reset.
            if ({busy,done,w_ready,a_ready,y_valid,y_last,skip_count,result,relu} !== '0)
                $fatal(1,"Reset did not clear array outputs");
            start=0; w_valid=0; a_valid=0; a_last=0; y_ready=0;
            @(negedge clk);
            rst_n=1;
            @(negedge clk);
            if (busy || done || y_valid) $fatal(1,"Stale state after reset");
        end
    endtask

    task automatic preload(input integer number, input logic [7:0] value);
        begin
            start=1; mode=2;
            @(negedge clk);
            start=0; weights={N{value}}; w_valid=1;
            repeat(number) begin
                if (!w_ready) $fatal(1,"Weight rejected");
                @(negedge clk);
            end
            w_valid=0;
        end
    endtask

    task automatic send_row(input bit final_row);
        begin
            if (!a_ready) $fatal(1,"Activation rejected");
            activations={N{8'hfd}}; // signed -3
            a_valid=1; a_last=final_row;
            @(negedge clk);
            a_valid=0; a_last=0;
        end
    endtask

    task automatic recovery;
        localparam logic [31:0] EXPECTED = -6*N;
        begin
            preload(N,8'd2);
            send_row(1);
            // First row is visible after 2*N-1 advancing edges including input.
            repeat(2*N-2) begin
                if (y_valid || done) $fatal(1,"Early recovery result");
                @(negedge clk);
            end
            if (!y_valid || !y_last || result !== {N{EXPECTED}} || relu !== '0)
                $fatal(1,"Incorrect signed result or ReLU after reset");
            y_ready=1;
            @(negedge clk);
            if (!done || busy || y_valid || skip_count !== 0)
                $fatal(1,"Bad completion after reset");
            y_ready=0;
        end
    endtask

    initial begin
        @(negedge clk);
        reset_now();
        preload(N-1,8'd7);
        reset_now();
        recovery();
        $display("PASS reset during LOAD");

        preload(N,0);
        send_row(0);
        send_row(0);
        if (skip_count == 0 || !a_ready) $fatal(1,"RUN setup failed");
        reset_now();
        recovery();
        $display("PASS reset during RUN");

        preload(N,0);
        send_row(1);
        while (!y_valid) @(negedge clk);
        repeat(3) @(negedge clk);
        if (!y_last || !y_valid || !busy || done) $fatal(1,"DRAIN setup failed");
        reset_now();
        recovery();
        $display("PASS reset during blocked DRAIN");
        $display("PASS N=%0d reset and recovery scenarios=3",N);
        $finish;
    end
endmodule
