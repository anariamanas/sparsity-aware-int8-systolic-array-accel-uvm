`timescale 1ns/1ps
// Record pre-update values at the handshake edge. Reset tests hold reset
// through a clock, so the previous sampled state identifies the aborted phase.
module array_trace #(parameter N=4)(
    input wire clk, rst_n, start, w_valid, w_ready, a_valid, a_ready,
    input wire y_valid, y_ready, y_last,
    input wire [1:0] mode, state, selected,
    input wire [8*N-1:0] weights, activations,
    input wire [32*N-1:0] result, relu
);
    integer fd;
    string path;
    initial begin
        if (!$value$plusargs("events=%s", path)) $fatal(1,"Missing events path");
        fd = $fopen(path,"w");
        if (fd == 0) $fatal(1,"Cannot open %s",path);
    end
    always @(posedge clk) begin
        if (!rst_n) $fdisplay(fd,"reset");
        else begin
            $fdisplay(fd,"state %0d",state);
            if (start && state==0) $fdisplay(fd,"start %0d",mode);
            if (w_valid && w_ready) $fdisplay(fd,"w %h",weights);
            if (a_valid && a_ready) $fdisplay(fd,"a %0d %h",selected,activations);
            if (y_valid && !y_ready) $fdisplay(fd,"stall %0d",y_last);
            if (y_valid && y_ready) $fdisplay(fd,"y %0d %h %h",y_last,result,relu);
        end
    end
    // The last tile finishes at the falling edge before another clock sample.
    final begin
        if (rst_n) $fdisplay(fd,"state %0d",state);
        $fclose(fd);
    end
endmodule
bind systolic_array array_trace #(.N(N)) trace_events (.*);
