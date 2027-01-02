`timescale 1ns/1ps
module top_tb #(parameter N=4);
    bit PCLK, PRESETn, PSEL, PENABLE, PWRITE;
    bit [7:0] PADDR;
    bit [31:0] PWDATA;
    bit [3:0] PSTRB;
    bit [2:0] PPROT;
    wire [31:0] PRDATA;
    wire PREADY, PSLVERR, irq;
    always #5 PCLK=!PCLK;
    logic [8*N-1:0] s_axis_w_tdata, s_axis_a_tdata;
    bit s_axis_w_tvalid, s_axis_w_tlast, s_axis_a_tvalid, s_axis_a_tlast;
    wire s_axis_w_tready, s_axis_a_tready;
    wire [32*N-1:0] m_axis_y_tdata;
    wire m_axis_y_tvalid, m_axis_y_tlast;
    bit m_axis_y_tready;
    accelerator_top #(.N(N)) dut(.*);
    // Internal signals are observation points only for the interface checkers.
    wire start=dut.start, busy=dut.busy, done=dut.done;
    wire weight_error=dut.weight_error, relu_en=dut.relu_en;
    wire [1:0] mode=dut.mode;
    wire [31:0] skip_count=dut.skip_count;
    apb_control_sva #(.N(N)) apb_checks(.*);
    array_axis_sva #(.N(N)) stream_checks(.clk(PCLK),.rst_n(PRESETn),.*);
    accelerator_top_sva #(.N(N)) top_checks(.*);
    top_coverage #(.N(N)) cov(.*);
    integer fd, rc, rows, skips[0:2], i, j, jobs, stalls, transfers;
    logic [8*N-1:0] w[0:N-1], a[0:31];
    logic [32*N-1:0] raw[0:31], rect[0:31];

    task automatic apb(input bit wr, input bit [7:0] addr,
                       input bit [31:0] data, input bit err);
        begin
            PSEL=1; PENABLE=0; PWRITE=wr; PADDR=addr;
            PWDATA=wr ? data : 0; PSTRB=wr ? 4'hf : 0;
            @(negedge PCLK);
            PENABLE=1;
            #2;
            if(!PREADY || PSLVERR!==err || (!wr && PRDATA!==data))
                $fatal(1,"APB job=%0d addr=%h err=%b data=%h expected=%h",jobs,addr,PSLVERR,PRDATA,data);
            @(negedge PCLK);
            PSEL=0; PENABLE=0; transfers=transfers+1;
        end
    endtask

    task automatic run_job(input integer sel, input bit rectify,
                           input integer fault, input bit abort_job, input bit stress);
        integer k, sent, got, tick;
        bit held, blocked, last_waited;
        begin
            apb(1,16,3,0);
            apb(1,4,{29'd0,rectify,sel[1:0]},0);
            apb(1,0,1,0);
            apb(0,8,1,0);
            if(irq) $fatal(1,"unexpected interrupt at launch");
            if(stress) begin
                apb(1,4,0,1);
                apb(1,0,1,1);
            end
            for(k=0;k<N;k=k+1) begin
                if(stress && k!=0 && k%2==0) @(negedge PCLK);
                if(!s_axis_w_tready || s_axis_a_tready) $fatal(1,"load");
                s_axis_w_tvalid=1; s_axis_w_tdata=w[k];
                s_axis_w_tlast=(k==N-1 && fault!=2) || (fault==1 && k==0);
                @(negedge PCLK);
                s_axis_w_tvalid=0;
            end
            if(fault!=0) begin
                apb(0,8,5,0);
                if(!irq) $fatal(1,"missing framing IRQ");
                apb(1,20,2,0);
                if(irq) $fatal(1,"framing IRQ clear");
            end
            sent=0; got=0; tick=0; held=0; blocked=0; last_waited=0;
            while(got<rows) begin
                if(!held) begin
                    s_axis_a_tvalid=sent<rows && (!stress || tick%7!=3);
                    s_axis_a_tlast=s_axis_a_tvalid && sent==rows-1;
                    if(sent<rows) s_axis_a_tdata=a[sent];
                end
                m_axis_y_tready=!stress || tick%9>=5;
                // Read status while the receiver explicitly holds the final beat.
                if(stress && m_axis_y_tvalid && m_axis_y_tlast && !last_waited) begin
                    if(sent!=rows) $fatal(1,"premature last");
                    m_axis_y_tready=0; last_waited=1;
                    apb(0,8,1,0);
                    apb(1,0,1,1);
                    stalls=stalls+4;
                end
                #2;
                if(irq || tick>500) $fatal(1,"early IRQ or timeout job=%0d",jobs);
                held=s_axis_a_tvalid && !s_axis_a_tready;
                if(s_axis_a_tvalid && s_axis_a_tready) sent=sent+1;
                blocked=m_axis_y_tvalid && !m_axis_y_tready;
                if(blocked) stalls=stalls+1;
                if(m_axis_y_tvalid) begin
                    if(got>=sent || m_axis_y_tlast!==(got==rows-1) ||
                       m_axis_y_tdata!==(rectify ? rect[got] : raw[got]))
                        $fatal(1,"result job=%0d row=%0d",jobs,got);
                    if(m_axis_y_tready) got=got+1;
                end
                tick=tick+1;
                @(negedge PCLK);
                if(abort_job && blocked) begin
                    PRESETn=0; s_axis_a_tvalid=0;
                    @(negedge PCLK);
                    if(irq || m_axis_y_tvalid) $fatal(1,"reset");
                    PRESETn=1;
                    apb(0,8,0,0); apb(0,12,0,0); apb(0,16,0,0);
                    return;
                end
            end
            if(abort_job || irq) $fatal(1,"unexpected completion");
            @(negedge PCLK);
            if(!irq) $fatal(1,"missing completion IRQ");
            apb(0,8,2,0);
            apb(0,20,1,0);
            apb(0,12,skips[sel],0);
            apb(1,20,1,0);
            if(irq) $fatal(1,"IRQ clear");
            jobs=jobs+1;
        end
    endtask
`ifdef TOP_WAVE_DEMO
    // Observe a single PE in the second row, without driving any DUT signals.
    wire pe_advance=dut.datapath.core.advance;
    wire pe_valid=dut.datapath.core.row[1].col[0].pe.valid_in;
    wire signed [7:0] pe_act=dut.datapath.core.row[1].col[0].pe.act_in;
    wire signed [7:0] pe_weight=dut.datapath.core.row[1].col[0].pe.weight_out;
    wire signed [15:0] pe_product=dut.datapath.core.row[1].col[0].pe.product;
    wire signed [31:0] pe_sum_in=dut.datapath.core.row[1].col[0].pe.acc_in;
    wire signed [31:0] pe_sum_out=dut.datapath.core.row[1].col[0].pe.acc_out;
    wire pe_skip=dut.datapath.core.row[1].col[0].pe.skip_pulse;
`endif
    initial begin
`ifdef TOP_WAVE_DEMO
        $dumpfile("build/top4.vcd");
        $dumpvars(0,top_tb);
`endif
        jobs=0; stalls=0; transfers=0;
        repeat(3) @(negedge PCLK);
        PRESETn=1; apb(0,24,N,0); apb(0,28,32'h00010000,0);
        fd=$fopen($sformatf("build/vectors%0d.txt",N),"r");
        if(fd==0) $fatal(1,"missing vectors");
        rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        while(rc==4) begin
            if(rows<1 || rows>32) $fatal(1,"rows");
            for(i=0;i<N;i=i+1)
                if($fscanf(fd,"%h",w[i])!=1) $fatal(1,"weight");
            for(i=0;i<rows;i=i+1)
                if($fscanf(fd,"%h %h %h",a[i],raw[i],rect[i])!=3) $fatal(1,"row");
`ifdef TOP_WAVE_DEMO
            if(jobs==0) begin
                // Compare identical traffic before changing the operands.
                run_job(0,0,0,0,0);
                run_job(1,0,0,0,0);
                run_job(2,1,0,0,1);
            end else begin
                // Signed products and nonzero incoming partial sums.
                run_job(2,0,0,0,0);
                break;
            end
`else
            if(jobs==0) begin
                run_job(2,1,1,1,1);
                run_job(1,0,1,0,1);
                run_job(2,1,2,0,1);
            end
            for(j=0;j<3;j=j+1) begin
                run_job(j,0,0,0,1);
                run_job(j,1,0,0,1);
                run_job(j,0,0,0,0);
                run_job(j,1,0,0,0);
            end
`endif
            rc=$fscanf(fd,"%d %d %d %d",rows,skips[0],skips[1],skips[2]);
        end
        $fclose(fd);
`ifdef TOP_WAVE_DEMO
        if(jobs!=4 || stalls==0) $fatal(1,"incomplete top demo");
        $display("PASS TOP DEMO N=%0d jobs=%0d stalls=%0d apb=%0d",N,jobs,stalls,transfers);
`else
        if(jobs!=1334 || stalls==0) $fatal(1,"coverage");
        cov.report();
        $display("PASS TOP N=%0d jobs=%0d stalls=%0d reset=1 apb=%0d",N,jobs,stalls,transfers);
`endif
        $finish;
    end
endmodule
