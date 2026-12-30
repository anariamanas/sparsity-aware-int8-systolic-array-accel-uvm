`timescale 1ns/1ps
module array_tb #(parameter N=4);
    bit clk, rst_n, start, w_valid, a_valid, a_last, y_ready;
    logic [1:0] mode;
    logic [8*N-1:0] weights, activations;
    wire w_ready, a_ready, y_valid, y_last, busy, done;
    wire [32*N-1:0] result, relu;
    wire [31:0] skip_count;
    systolic_array #(.N(N)) dut(.*);
    always #5 clk = ~clk;

    integer fd, rows, tiles, outputs, stalls;
    integer skips [0:3];
    logic [8*N-1:0] w [0:N-1], a [0:31];
    logic [32*N-1:0] expected [0:31], rectified [0:31];

`ifdef USE_SVA
    assert property (@(posedge clk) disable iff (!rst_n)
        y_valid && !y_ready |=> y_valid && $stable({result,relu,y_last,skip_count}));
    assert property (@(posedge clk) disable iff (!rst_n) y_last |-> y_valid);
    assert property (@(posedge clk) disable iff (!rst_n)
        done |-> $past(y_valid && y_ready && y_last));
`endif

    task automatic run_tile(input integer sel, input bit stress);
        integer sent, received, tick, active, i;
        integer due [0:31];
        bit blocked, held;
        logic [32*N-1:0] saved;
        logic saved_last;
        logic [31:0] count;
        begin
            @(negedge clk);
            start=1; mode=sel[1:0]; y_ready=1;
            @(negedge clk);
            start=0; mode=0; // verify that the mode was latched
            for(i=0;i<N;i=i+1) begin
                if(stress) begin
                    w_valid=0; weights='1;
                    @(negedge clk);
                end
                if(!w_ready) $fatal(1,"load refused");
                w_valid=1; weights=w[i];
                @(negedge clk);
            end
            w_valid=0;
            sent=0; received=0; active=0; tick=0; blocked=0; held=0;
            while(received<rows) begin
                // Drive at falling edge, sample settled values before rising edge.
                if(!held) begin
                    a_valid=(sent<rows) && (!stress || tick%5!=2);
                    a_last=a_valid && sent==rows-1;
                    activations=a[sent];
                end
                y_ready=!stress || tick%4==3;
                #2;
                if(blocked && (!y_valid || result!==saved || y_last!==saved_last ||
                               skip_count!==count)) $fatal(1,"stall instability");
                blocked=y_valid && !y_ready;
                saved=result; saved_last=y_last; count=skip_count;
                if(blocked) stalls=stalls+1;
                if(a_ready !== (sent<rows && !blocked)) $fatal(1,"unexpected ready");
                held=a_valid && !a_ready;
                if(a_valid && a_ready) begin
                    due[sent]=active+2*N-1;
                    sent=sent+1;
                end
                if(y_valid !== (received<sent && active==due[received]))
                    $fatal(1,"timing error tile=%0d active=%0d row=%0d",tiles,active,received);
                if(y_valid) begin
                    if(result!==expected[received] || relu!==rectified[received] ||
                       y_last!==(received==rows-1))
                        $fatal(1,"tile %0d mode %0d row %0d got %h expected %h",
                            tiles,sel,received,result,expected[received]);
                    if(y_ready) begin
                        received=received+1;
                        outputs=outputs+1;
                    end
                end
                if(!blocked) active=active+1;
                tick=tick+1;
                if(tick>500 || done || !busy) $fatal(1,"timeout or early completion");
                @(negedge clk);
            end
            if(!done || busy || y_valid || skip_count!==skips[sel])
                $fatal(1,"completion error mode %0d skips %0d expected %0d",sel,skip_count,skips[sel]);
            tiles=tiles+1;
        end
    endtask

    integer i,j,rc;
    initial begin
        if($test$plusargs("wave")) begin
            $dumpfile("build/array.vcd"); $dumpvars(0,array_tb);
        end
        tiles=0; outputs=0; stalls=0;
        repeat(3) @(negedge clk);
        rst_n=1;
        fd=$fopen($sformatf("build/vectors%0d.txt",N),"r");
        if(fd==0) $fatal(1,"missing vectors");
        rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        while(rc==4) begin
            skips[3]=0;
            for(i=0;i<N;i=i+1)
                if($fscanf(fd,"%h",w[i])!=1) $fatal(1,"weight file");
            for(i=0;i<rows;i=i+1)
                if($fscanf(fd,"%h %h %h",a[i],expected[i],rectified[i])!=3) $fatal(1,"data file");
            for(j=0;j<4;j=j+1) begin
                run_tile(j,0);
                run_tile(j,1);
            end
            if($test$plusargs("demo")) rc=0; else
            rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        end
        if(!$test$plusargs("demo") && tiles!=888) $fatal(1,"incomplete vectors");
        $display("PASS N=%0d tiles=%0d rows=%0d stalled cycles=%0d",N,tiles,outputs,stalls);
        $finish;
    end
endmodule
