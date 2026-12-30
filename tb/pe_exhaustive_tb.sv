`timescale 1ns/1ps
// All signed INT8 pairs for each runtime mode. Keep the original PE tests
// for stalls, reset, bubbles and compile-time configurations.
module pe_exhaustive_tb;
    bit clk, rst_n, en, weight_load, valid_in, last_in;
    logic [1:0] gate_mode;
    logic signed [7:0] act_in, weight_in;
    logic signed [31:0] acc_in;
    wire signed [7:0] act_out, weight_out;
    wire signed [31:0] acc_out;
    wire valid_out, last_out, skip_pulse;
    pe_sparse #(.COMPILE_MODE(2)) dut(.*);
    always #5 clk = ~clk;

    integer m,w,a,skips;
    logic signed [31:0] expected;
    bit should_skip;
    initial begin
        repeat(2) @(negedge clk);
        rst_n=1;
        for(m=0;m<3;m=m+1) begin
            gate_mode=m[1:0];
            skips=0;
            for(w=-128;w<=127;w=w+1) begin
                en=0; valid_in=0; weight_load=1;
                weight_in=w[7:0];
                @(negedge clk);
                weight_load=0; en=1; valid_in=1;
                for(a=-128;a<=127;a=a+1) begin
                    act_in=a[7:0];
                    last_in=(a==127);
                    // One partial sum per pair, identical across modes.
                    case ((a+128)%3)
                        0: acc_in=32'sh7fffffff;
                        1: acc_in=32'sh80000000;
                        default: acc_in=32'sd17;
                    endcase
                    expected=acc_in+a*w;
                    should_skip=(m==1 && w==0) || (m==2 && (a==0 || w==0));
                    @(negedge clk);
                    if(acc_out!==expected || skip_pulse!==should_skip ||
                       valid_out!==1'b1 || last_out!==last_in ||
                       act_out!==act_in || weight_out!==weight_in)
                        $fatal(1,"V%0d a=%0d w=%0d expected=%0d actual=%0d skip=%b",
                               m,a,w,expected,acc_out,skip_pulse);
                    if(skip_pulse) skips=skips+1;
                end
            end
            $display("PASS V%0d pairs=65536 skips=%0d",m,skips);
        end
        $finish;
    end
endmodule
