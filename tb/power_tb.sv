`timescale 1ns/1ps
`ifndef ARRAY_SIZE
`define ARRAY_SIZE 8
`endif
module power_tb;
    localparam integer N=`ARRAY_SIZE, ROWS=64, TILES=10;
    bit clk, rst_n, start, w_valid, a_valid, a_last, y_ready;
    logic [1:0] mode;
    logic [8*N-1:0] weights, activations;
    wire w_ready, a_ready, y_valid, y_last, busy, done;
    wire [32*N-1:0] result, relu;
    wire [31:0] skip_count;
`ifdef RTL_CHECK
    systolic_array #(.N(N)) dut(.*);
`else
    power_dut dut(.*);
`endif
    always #5 clk=~clk;
    integer fd, sel, t, i, cycle, got, total;
    integer skips[0:2];
    logic [8*N-1:0] w[0:N-1], a[0:ROWS-1];
    logic [32*N-1:0] raw[0:ROWS-1], rect[0:ROWS-1];
    initial begin
        fd=$fopen("stim.txt","r");
        if (fd==0 || $fscanf(fd,"%d",sel)!=1 || sel<0 || sel>2) $fatal(1,"Bad stimulus");
        mode=sel[1:0]; weights=0; activations=0; total=0;
        // Allow glbl power-on reset to finish. SAIF starts at 200 ns.
        repeat(18) @(negedge clk);
        rst_n=1; y_ready=1;
        repeat(3) @(negedge clk);
        for(t=0;t<TILES;t=t+1) begin
            if ($fscanf(fd,"%d %d %d",skips[0],skips[1],skips[2])!=3) $fatal(1,"Counts");
            for(i=0;i<N;i=i+1)
                if ($fscanf(fd,"%h",w[i])!=1) $fatal(1,"Weight");
            for(i=0;i<ROWS;i=i+1)
                if ($fscanf(fd,"%h %h %h",a[i],raw[i],rect[i])!=3) $fatal(1,"Row");
            start=1;
            @(negedge clk); start=0;
            for(i=0;i<N;i=i+1) begin
                if(w_ready!==1'b1) $fatal(1,"Weight refused");
                w_valid=1; weights=w[i];
                @(negedge clk);
            end
            w_valid=0; weights=0; got=0;
            for(cycle=0;cycle<ROWS+2*N-1;cycle=cycle+1) begin
                a_valid=(cycle<ROWS); a_last=(cycle==ROWS-1);
                if(a_valid) activations=a[cycle]; else activations=0;
                #2;
                if(a_ready!==a_valid || y_valid!==(cycle>=2*N-1) || done!==0)
                    $fatal(1,"Timing tile=%0d cycle=%0d",t,cycle);
                if(y_valid) begin
                    if(result!==raw[got] || relu!==rect[got] || y_last!==(got==ROWS-1))
                        $fatal(1,"Data tile=%0d row=%0d",t,got);
                    got=got+1;
                end
                @(negedge clk);
            end
            if(done!==1'b1 || busy!==0 || got!=ROWS || skip_count!==skips[sel])
                $fatal(1,"Completion tile=%0d",t);
            total=total+skips[sel];
        end
        $fclose(fd);
        $display("POWER_PASS N=%0d V%0d rows=%0d skips=%0d",N,sel,TILES*ROWS,total);
        $finish;
    end
endmodule
